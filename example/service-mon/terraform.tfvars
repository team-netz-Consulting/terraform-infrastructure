# Anmeldedaten ausschließlich über TF_VAR_netscaler_* setzen.
netprofile_name  = "netprf_service_mon"
netprofile_srcip = "192.0.2.20"
nssave_timestamp = "20261119"

# Service-Standard und vollständige Portgruppen-Overrides ohne mode.
cs_services = {
  "app-shared" = {
    "environment" = "e2p"
    "stage"       = "prod"
    "cs_vip"      = "192.0.2.11"
    "local_site"  = "wi"
    "remote_site" = "mz"
    "portgroups" = {
      "portgroup001" = {
        "ports" = [443, 8443]
        "local_members" = [
          {
            "server_name" = "app-wi-01"
            "server_ip"   = "198.51.100.10"
          }
        ]
        "remote_members" = [
          {
            "server_name" = "app-mz-01"
            "server_ip"   = "203.0.113.10"
          }
        ]
      }
    }
    "monitoring" = {
      "success_policy" = "all"
      "monitors" = {
        "tcp_connect" = {
          "type"             = "TCP"
          "interval_seconds" = 5
          "timeout_seconds"  = 3
          "retries"          = 3
        }
        "http_status" = {
          "type"           = "HTTP"
          "secure"         = true
          "http_request"   = "GET /health"
          "response_codes" = [200]
          "headers" = {
            "host" = "app.example.org"
          }
          "interval_seconds" = 5
          "timeout_seconds"  = 3
          "retries"          = 3
        }
        "http_content" = {
          "type"   = "HTTP-ECV"
          "secure" = true
          "send"   = "GET /ready"
          "recv"   = "READY"
          "headers" = {
            "host" = "app.example.org"
          }
          "interval_seconds" = 5
          "timeout_seconds"  = 3
          "retries"          = 3
        }
      }
    }
  }
  "app-per-port" = {
    "environment" = "e2p"
    "stage"       = "prod"
    "cs_vip"      = "192.0.2.13"
    "local_site"  = "wi"
    "remote_site" = "mz"
    "portgroups" = {
      "portgroup001" = {
        "ports" = [443, 8443]
        "local_members" = [
          {
            "server_name" = "app-wi-01"
            "server_ip"   = "198.51.100.10"
          }
        ]
        "remote_members" = [
          {
            "server_name" = "app-mz-01"
            "server_ip"   = "203.0.113.10"
          }
        ]
        "monitoring_by_port" = {
          "443" = {
            "success_policy" = "all"
            "monitors" = {
              "tcp_connect" = {
                "type"             = "TCP"
                "interval_seconds" = 5
                "timeout_seconds"  = 3
                "retries"          = 3
              }
              "http_status" = {
                "type"           = "HTTP"
                "secure"         = true
                "http_request"   = "GET /health"
                "response_codes" = [200]
                "headers" = {
                  "host" = "app.example.org"
                }
                "interval_seconds" = 5
                "timeout_seconds"  = 3
                "retries"          = 3
              }
              "http_content" = {
                "type"   = "HTTP-ECV"
                "secure" = true
                "send"   = "GET /ready"
                "recv"   = "READY"
                "headers" = {
                  "host" = "app.example.org"
                }
                "interval_seconds" = 5
                "timeout_seconds"  = 3
                "retries"          = 3
              }
            }
          }
          "8443" = {
            "success_policy" = "all"
            "monitors" = {
              "tcp_connect" = {
                "type"             = "TCP"
                "interval_seconds" = 5
                "timeout_seconds"  = 3
                "retries"          = 3
              }
            }
          }
        }
      }
    }
  }
}

lb_services   = {}
gslb_services = {}
monitors      = {}
