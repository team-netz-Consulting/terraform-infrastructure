# Monitor-Schema 1.2.0 (2026-11-19)
# Neue Definitionen: Identität über normalisierte Konfiguration.
# Vorhandene Monitore: reine Namensreferenzen ohne Monitor-Ressource.
variable "monitor_name_prefix" {
  type        = string
  default     = "mon"
  description = "Vorläufiges Namenspräfix für generierte Monitore."
  validation {
    condition     = can(regex("^[A-Za-z][A-Za-z0-9_-]{0,30}$", var.monitor_name_prefix))
    error_message = "monitor_name_prefix: Buchstabe, danach maximal 30 Buchstaben/Ziffern/_/-."
  }
}

variable "monitor_name_overrides" {
  type        = map(string)
  default     = {}
  description = "Optionaler ADC-Name pro vollständigem Konfigurations-Hash (siehe monitor_inventory). Unabhängig von der Deduplizierung."
}

locals {
  monitor_selections = {
    for port_key, config in local.port_configs : port_key => {
      enabled        = config.monitoring != null
      success_policy = try(config.monitoring.success_policy, "all")
      definitions    = config.monitoring == null ? tomap({}) : config.monitoring.monitors
    }
  }

  # Reihenfolge von Headern, Antwortcodes und Monitor-IDs ändert keine Identität.
  monitor_requests = flatten([
    for port_key, selection in local.monitor_selections : [
      for monitor_id, monitor in selection.definitions : {
        port_key   = port_key
        monitor_id = monitor_id
        config = {
          type          = coalesce(monitor.type, "INVALID")
          interval      = coalesce(monitor.interval_seconds, 5)
          resptimeout   = coalesce(monitor.timeout_seconds, 3)
          retries       = coalesce(monitor.retries, 3)
          destport      = monitor.destination_port
          secure        = monitor.type == "TCP" ? null : (coalesce(monitor.secure, false) ? "YES" : "NO")
          httprequest   = monitor.http_request
          respcode      = length(coalesce(monitor.response_codes, [])) == 0 ? null : sort(distinct([for code in monitor.response_codes : tostring(code)]))
          customheaders = length(coalesce(monitor.headers, {})) == 0 ? null : join("", sort([for key, value in monitor.headers : "${lower(key)}: ${value}\r\n"]))
          send          = monitor.send
          recv          = monitor.recv
        }
      } if monitor.existing_monitor == null
    ]
  ])

  # Gruppierung analog zu server_groups in servers.tf; volle SHA-256-Schlüssel
  # ergeben stabile for_each-Adressen auch bei Umbenennung oder neuen Verbrauchern.
  monitor_groups = {
    for request in local.monitor_requests : sha256(jsonencode(request.config)) => request...
  }
  generated_monitors = {
    for fingerprint, requests in local.monitor_groups : fingerprint => requests[0].config
  }
  generated_monitor_names = {
    for fingerprint, monitor in local.generated_monitors : fingerprint => lookup(
      var.monitor_name_overrides, fingerprint,
      "${var.monitor_name_prefix}_${lower(replace(monitor.type, "-", "_"))}_${substr(fingerprint, 0, 16)}"
    )
  }

  generated_port_monitor_keys = {
    for port_key, selection in local.monitor_selections : port_key => toset([
      for request in local.monitor_requests : sha256(jsonencode(request.config)) if request.port_key == port_key
    ])
  }
  existing_port_monitor_names = {
    for port_key, selection in local.monitor_selections : port_key => toset([
      for monitor in values(selection.definitions) : monitor.existing_monitor if monitor.existing_monitor != null
    ])
  }
  existing_monitor_names = toset(flatten([for names in values(local.existing_port_monitor_names) : tolist(names)]))

  port_monitor_thresholds = {
    for port_key, selection in local.monitor_selections : port_key => (
      selection.enabled ? (selection.success_policy == "any" ? 1 : length(local.generated_port_monitor_keys[port_key]) + length(local.existing_port_monitor_names[port_key])) : null
    )
  }

  local_monitor_bindings = merge([
    for port_key, config in local.port_configs : merge(
      { for fingerprint in local.generated_port_monitor_keys[port_key] : jsonencode([port_key, "generated", fingerprint]) => {
        port_key = port_key, generated_key = fingerprint, monitor_name = local.generated_monitor_names[fingerprint], external = false
      } },
      { for name in local.existing_port_monitor_names[port_key] : jsonencode([port_key, "existing", name]) => {
        port_key = port_key, generated_key = null, monitor_name = name, external = true
      } },
      { for monitor in config.monitors : jsonencode([port_key, "legacy", monitor]) => {
        port_key = port_key, generated_key = null, monitor_name = monitor, external = false
      } }
    )
  ]...)
  remote_monitor_bindings = {
    for key, binding in local.local_monitor_bindings : key => binding if local.port_configs[binding.port_key].has_remote
  }

  monitoring_services = {
    for service in local.backend_services : service.service_key => service
    if service.monitoring != null || anytrue([for group in values(service.portgroups) : length(group.monitoring_by_port) > 0])
  }
  valid_monitor_structure = alltrue([
    for service in values(local.monitoring_services) :
    (service.monitoring == null ? true : length(service.monitoring.monitors) > 0 && contains(["all", "any"], service.monitoring.success_policy)) &&
    alltrue([for group in values(service.portgroups) :
      length(setsubtract(toset(keys(group.monitoring_by_port)), toset([for port in group.ports : tostring(port)]))) == 0 &&
      alltrue([for binding in values(group.monitoring_by_port) : length(binding.monitors) > 0 && contains(["all", "any"], binding.success_policy)]) &&
      alltrue([for port in group.ports : service.monitoring != null || contains(keys(group.monitoring_by_port), tostring(port))])
    ]) && length(service.monitors) == 0 && alltrue([for group in values(service.portgroups) : length(coalesce(group.monitors, toset([]))) == 0])
  ])
  # Validate every declared configuration, including a fully overridden default.
  declared_monitor_bindings = flatten([
    for service in local.backend_services : concat(
      service.monitoring == null ? [] : [service.monitoring],
      flatten([for group in values(service.portgroups) : values(group.monitoring_by_port)])
    )
  ])

  declared_generated_monitors = flatten([
    for binding in local.declared_monitor_bindings : [
      for id, monitor in binding.monitors : {
        id = id
        monitor = merge(monitor, {
          type             = coalesce(monitor.type, "INVALID")
          interval_seconds = coalesce(monitor.interval_seconds, 5)
          timeout_seconds  = coalesce(monitor.timeout_seconds, 3)
          retries          = coalesce(monitor.retries, 3)
          secure           = coalesce(monitor.secure, false)
          headers          = coalesce(monitor.headers, {})
          response_codes   = coalesce(monitor.response_codes, [])
        })
      } if monitor.existing_monitor == null
    ]
  ])
  declared_existing_monitors = flatten([
    for binding in local.declared_monitor_bindings : [
      for id, monitor in binding.monitors : { id = id, monitor = monitor } if monitor.existing_monitor != null
    ]
  ])
  valid_existing_monitor_parameters = alltrue([
    for item in local.declared_existing_monitors :
    can(regex("^[A-Za-z][A-Za-z0-9_-]*$", item.id)) &&
    can(regex("^[A-Za-z0-9_][A-Za-z0-9_.-]{0,126}$", item.monitor.existing_monitor)) &&
    alltrue([for key, value in item.monitor : value == null if key != "existing_monitor"])
  ])

  valid_monitor_parameters = alltrue(flatten([
    for item in local.declared_generated_monitors : [
      for id, monitor in { (item.id) = item.monitor } :
      can(regex("^[A-Za-z][A-Za-z0-9_-]*$", id)) && contains(["TCP", "HTTP", "HTTP-ECV"], monitor.type) &&
      monitor.interval_seconds >= 1 && floor(monitor.interval_seconds) == monitor.interval_seconds &&
      monitor.timeout_seconds >= 1 && floor(monitor.timeout_seconds) == monitor.timeout_seconds && monitor.timeout_seconds < monitor.interval_seconds &&
      monitor.retries >= 1 && floor(monitor.retries) == monitor.retries &&
      (monitor.destination_port == null ? true : monitor.destination_port >= 1 && monitor.destination_port <= 65535 && floor(monitor.destination_port) == monitor.destination_port) &&
      length(distinct([for header in keys(monitor.headers) : lower(header)])) == length(monitor.headers) &&
      alltrue([for header, value in monitor.headers : can(regex("^[A-Za-z0-9-]+$", header)) && length(regexall("[\r\n]", value)) == 0]) &&
      (monitor.type == "TCP" ? (!monitor.secure && length(monitor.headers) == 0 && monitor.http_request == null && length(monitor.response_codes) == 0 && monitor.send == null && monitor.recv == null) : true) &&
      (monitor.type == "HTTP" ? (try(length(trimspace(monitor.http_request)) > 0, false) && length(monitor.response_codes) > 0 && length(distinct(monitor.response_codes)) == length(monitor.response_codes) && alltrue([for code in monitor.response_codes : code >= 100 && code <= 599 && floor(code) == code]) && monitor.send == null && monitor.recv == null) : true) &&
      (monitor.type == "HTTP-ECV" ? (try(length(trimspace(monitor.send)) > 0, false) && try(length(trimspace(monitor.recv)) > 0, false) && monitor.http_request == null && length(monitor.response_codes) == 0) : true)
    ]
  ]))

  valid_monitor_names = (
    length(distinct(values(local.generated_monitor_names))) == length(local.generated_monitor_names) &&
    length(setintersection(toset(values(local.generated_monitor_names)), toset(keys(var.monitors)))) == 0 &&
    length(setintersection(toset([for item in local.declared_existing_monitors : item.monitor.existing_monitor]), setunion(toset(values(local.generated_monitor_names)), toset(keys(var.monitors))))) == 0 &&
    length(setsubtract(toset(keys(var.monitor_name_overrides)), toset(keys(local.generated_monitors)))) == 0 &&
    alltrue([for name in values(local.generated_monitor_names) : can(regex("^[A-Za-z0-9_][A-Za-z0-9_.-]{0,126}$", name))])
  )
}

resource "terraform_data" "monitor_validation" {
  input = sha256(jsonencode({ generated = local.generated_monitors, existing = local.existing_monitor_names }))
  lifecycle {
    precondition {
      condition     = local.valid_monitor_structure
      error_message = "monitoring: Jeder Port benötigt einen Service-Standard oder einen vollständigen Override in seiner Portgruppe. Leere Listen, fremde Ports und alte Monitorlisten sind nicht erlaubt."
    }
    precondition {
      condition     = local.valid_monitor_parameters && local.valid_existing_monitor_parameters
      error_message = "Ungültige Monitorparameter: Typ/Pflichtfelder, Zeitlimits, Ports, Codes oder Header prüfen. existing_monitor darf keine weiteren Definitionsparameter enthalten."
    }
    precondition {
      condition     = local.valid_monitor_names
      error_message = "Monitornamen kollidieren, sind ungültig oder ein Namens-Override verweist auf einen unbekannten Konfigurations-Hash."
    }
  }
}

resource "citrixadc_lbmonitor" "generated" {
  for_each = local.generated_monitors

  monitorname   = local.generated_monitor_names[each.key]
  type          = each.value.type
  interval      = each.value.interval
  units3        = "SEC"
  resptimeout   = each.value.resptimeout
  units4        = "SEC"
  retries       = each.value.retries
  destport      = each.value.destport
  secure        = each.value.secure
  httprequest   = each.value.httprequest
  respcode      = each.value.respcode
  customheaders = each.value.customheaders
  send          = each.value.send
  recv          = each.value.recv
  depends_on    = [terraform_data.monitor_validation]
}

output "monitor_inventory" {
  description = "Konfigurations-Hashes und Namen zur späteren Namensabstimmung; keine Header oder sonstigen Monitorparameter."
  value = {
    names                    = local.generated_monitor_names
    unique_monitors          = length(local.generated_monitors)
    existing_names           = sort(tolist(local.existing_monitor_names))
    unique_existing_monitors = length(local.existing_monitor_names)
    local_bindings           = length(local.local_monitor_bindings)
    remote_bindings          = length(local.remote_monitor_bindings)
    thresholds               = local.port_monitor_thresholds
    server_count             = length(local.servers)
  }
}
