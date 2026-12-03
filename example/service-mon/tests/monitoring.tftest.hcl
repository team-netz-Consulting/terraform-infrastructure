mock_provider "citrixadc" {}
variables {
  netscaler_endpoint = "https://192.0.2.254"
  netscaler_username = "test"
  netscaler_password = "not-used-by-mock"
}
run "defaults_and_port_overrides" {
  command = plan
  assert {
    condition     = output.monitor_inventory.unique_monitors == 3
    error_message = "defaults_and_port_overrides"
  }
  assert {
    condition     = output.monitor_inventory.local_bindings == 10 && output.monitor_inventory.remote_bindings == 10
    error_message = "defaults_and_port_overrides"
  }
  assert {
    condition     = output.monitor_inventory.server_count == 2
    error_message = "defaults_and_port_overrides"
  }
  assert {
    condition     = citrixadc_servicegroup.local["cs:app-shared:portgroup001:443"].monthreshold == 3 && citrixadc_servicegroup.remote["cs:app-shared:portgroup001:443"].monthreshold == 3
    error_message = "defaults_and_port_overrides"
  }
  assert {
    condition     = alltrue([for item in citrixadc_servicegroup_lbmonitor_binding.local : item.weight == 1])
    error_message = "defaults_and_port_overrides"
  }
}

run "alias_and_default_dedup" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
            "first" = {
              "type" = "TCP"
            }
            "alias" = {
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
  assert {
    condition     = output.monitor_inventory.unique_monitors == 1 && output.monitor_inventory.local_bindings == 2
    error_message = "alias_and_default_dedup"
  }
  assert {
    condition     = output.monitor_inventory.thresholds["cs:test:portgroup001:443"] == 1
    error_message = "alias_and_default_dedup"
  }
}

run "override_replaces_list_and_policy" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
            "monitoring_by_port" = {
              "443" = {
                "success_policy" = "all"
                "monitors" = {
                  "http" = {
                    "type"           = "HTTP"
                    "secure"         = true
                    "http_request"   = "GET /health"
                    "response_codes" = [200, 204]
                    "headers" = {
                      "Host"   = "app.example.org"
                      "X-Mode" = "ok"
                    }
                  }
                  "other" = {
                    "type"             = "TCP"
                    "interval_seconds" = 10
                  }
                }
              }
            }
          }
        }
        "monitoring" = {
          "success_policy" = "any"
          "monitors" = {
            "shared_tcp" = {
              "type" = "TCP"
            }
          }
        }
      }
    }
  }
  assert {
    condition     = output.monitor_inventory.unique_monitors == 3 && output.monitor_inventory.local_bindings == 3
    error_message = "override_replaces_list_and_policy"
  }
  assert {
    condition     = output.monitor_inventory.thresholds["cs:test:portgroup001:443"] == 2 && output.monitor_inventory.thresholds["cs:test:portgroup001:8443"] == 1
    error_message = "override_replaces_list_and_policy"
  }
}

run "identical_override_dedup" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
            "monitoring_by_port" = {
              "443" = {
                "success_policy" = "all"
                "monitors" = {
                  "other_alias" = {
                    "type" = "TCP"
                  }
                }
              }
            }
          }
        }
        "monitoring" = {
          "success_policy" = "all"
          "monitors" = {
            "first" = {
              "type" = "TCP"
            }
          }
        }
      }
    }
  }
  assert {
    condition     = output.monitor_inventory.unique_monitors == 1 && output.monitor_inventory.local_bindings == 2
    error_message = "identical_override_dedup"
  }
}

run "ports_without_default" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
            "monitoring_by_port" = {
              "443" = {
                "success_policy" = "all"
                "monitors" = {
                  "tcp" = {
                    "type" = "TCP"
                  }
                }
              }
              "8443" = {
                "success_policy" = "all"
                "monitors" = {
                  "tcp" = {
                    "type" = "TCP"
                  }
                }
              }
            }
          }
        }
      }
    }
  }
  assert {
    condition     = output.monitor_inventory.unique_monitors == 1 && output.monitor_inventory.local_bindings == 2
    error_message = "ports_without_default"
  }
}

run "empty_override_map_inherits" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
            "monitoring_by_port" = {}
          }
        }
        "monitoring" = {
          "success_policy" = "all"
          "monitors" = {
            "tcp" = {
              "type" = "TCP"
            }
          }
        }
      }
    }
  }
  assert {
    condition     = output.monitor_inventory.unique_monitors == 1 && output.monitor_inventory.local_bindings == 2
    error_message = "empty_override_map_inherits"
  }
}

run "cross_cs_lb_dedup" {
  command = plan
  variables {
    cs_services = {
      "cs_example" = {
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
            "tcp" = {
              "type" = "TCP"
            }
          }
        }
      }
    }
    lb_services = {
      "lb_example" = {
        "environment" = "e2p"
        "stage"       = "prod"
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
            "tcp" = {
              "type" = "TCP"
            }
          }
        }
        "lb_vip" = "192.0.2.11"
      }
    }
  }
  assert {
    condition     = output.monitor_inventory.unique_monitors == 1 && output.monitor_inventory.local_bindings == 4 && output.monitor_inventory.server_count == 2
    error_message = "cross_cs_lb_dedup"
  }
}

run "different_parameters" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
            "a" = {
              "type" = "TCP"
            }
            "b" = {
              "type"             = "TCP"
              "interval_seconds" = 10
            }
          }
        }
      }
    }
  }
  assert {
    condition     = output.monitor_inventory.unique_monitors == 2
    error_message = "different_parameters"
  }
}

run "different_destination_port" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
            "a" = {
              "type" = "TCP"
            }
            "b" = {
              "type"             = "TCP"
              "destination_port" = 9443
            }
          }
        }
      }
    }
  }
  assert {
    condition     = output.monitor_inventory.unique_monitors == 2
    error_message = "different_destination_port"
  }
}

run "headers_and_code_order" {
  command = plan
  variables {
    cs_services = {
      "first" = {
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
            "a" = {
              "type"           = "HTTP"
              "secure"         = true
              "http_request"   = "GET /health"
              "response_codes" = [200, 204]
              "headers" = {
                "Host"   = "app.example.org"
                "X-Mode" = "ok"
              }
            }
          }
        }
      }
      "second" = {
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
            "b" = {
              "type"           = "HTTP"
              "secure"         = true
              "http_request"   = "GET /health"
              "response_codes" = [204, 200]
              "headers" = {
                "host"   = "app.example.org"
                "x-mode" = "ok"
              }
            }
          }
        }
      }
    }
  }
  assert {
    condition     = output.monitor_inventory.unique_monitors == 1 && output.monitor_inventory.local_bindings == 4
    error_message = "headers_and_code_order"
  }
}

run "no_remote" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
            "remote_members" = []
          }
        }
        "monitoring" = {
          "success_policy" = "all"
          "monitors" = {
            "tcp" = {
              "type" = "TCP"
            }
          }
        }
      }
    }
  }
  assert {
    condition     = output.monitor_inventory.remote_bindings == 0
    error_message = "no_remote"
  }
}

run "legacy" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
        "monitors" = [
          "legacy_tcp"
        ]
      }
    }
    monitors = {
      "legacy_tcp" = {
        "type" = "TCP"
      }
    }
  }
  assert {
    condition     = output.monitor_inventory.unique_monitors == 0 && output.monitor_inventory.local_bindings == 2
    error_message = "legacy"
  }
  assert {
    condition     = output.monitor_inventory.thresholds["cs:test:portgroup001:443"] == null
    error_message = "legacy"
  }
}

run "no_monitoring" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
      }
    }
  }
  assert {
    condition     = output.monitor_inventory.unique_monitors == 0 && output.monitor_inventory.local_bindings == 0
    error_message = "no_monitoring"
  }
}

run "reject_missing_port" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
            "monitoring_by_port" = {
              "443" = {
                "success_policy" = "all"
                "monitors" = {
                  "tcp" = {
                    "type" = "TCP"
                  }
                }
              }
            }
          }
        }
      }
    }
  }
  expect_failures = [terraform_data.monitor_validation]
}

run "reject_foreign_port" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
            "monitoring_by_port" = {
              "9999" = {
                "success_policy" = "all"
                "monitors" = {
                  "tcp" = {
                    "type" = "TCP"
                  }
                }
              }
            }
          }
        }
        "monitoring" = {
          "success_policy" = "all"
          "monitors" = {
            "tcp" = {
              "type" = "TCP"
            }
          }
        }
      }
    }
  }
  expect_failures = [terraform_data.monitor_validation]
}

run "reject_empty_default" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
          "monitors"       = {}
        }
      }
    }
  }
  expect_failures = [terraform_data.monitor_validation]
}

run "reject_empty_override" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
            "monitoring_by_port" = {
              "443" = {
                "success_policy" = "all"
                "monitors"       = {}
              }
            }
          }
        }
        "monitoring" = {
          "success_policy" = "all"
          "monitors" = {
            "tcp" = {
              "type" = "TCP"
            }
          }
        }
      }
    }
  }
  expect_failures = [terraform_data.monitor_validation]
}

run "reject_policy" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
            "monitoring_by_port" = {
              "443" = {
                "success_policy" = "invalid"
                "monitors" = {
                  "tcp" = {
                    "type" = "TCP"
                  }
                }
              }
            }
          }
        }
        "monitoring" = {
          "success_policy" = "all"
          "monitors" = {
            "tcp" = {
              "type" = "TCP"
            }
          }
        }
      }
    }
  }
  expect_failures = [terraform_data.monitor_validation]
}

run "reject_timeout" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
            "tcp" = {
              "type"             = "TCP"
              "interval_seconds" = 5
              "timeout_seconds"  = 5
            }
          }
        }
      }
    }
  }
  expect_failures = [terraform_data.monitor_validation]
}

run "reject_tcp_http_fields" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
            "tcp" = {
              "type"         = "TCP"
              "http_request" = "GET /"
            }
          }
        }
      }
    }
  }
  expect_failures = [terraform_data.monitor_validation]
}

run "reject_http_missing_codes" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
            "http" = {
              "type"         = "HTTP"
              "http_request" = "GET /"
            }
          }
        }
      }
    }
  }
  expect_failures = [terraform_data.monitor_validation]
}

run "reject_ecv_missing_recv" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
            "ecv" = {
              "type" = "HTTP-ECV"
              "send" = "GET /"
            }
          }
        }
      }
    }
  }
  expect_failures = [terraform_data.monitor_validation]
}

run "reject_duplicate_headers" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
            "http" = {
              "type"           = "HTTP"
              "secure"         = true
              "http_request"   = "GET /health"
              "response_codes" = [200, 204]
              "headers" = {
                "Host" = "a"
                "host" = "b"
              }
            }
          }
        }
      }
    }
  }
  expect_failures = [terraform_data.monitor_validation]
}

run "reject_invalid_overridden_default" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
            "monitoring_by_port" = {
              "443" = {
                "success_policy" = "all"
                "monitors" = {
                  "tcp" = {
                    "type" = "TCP"
                  }
                }
              }
              "8443" = {
                "success_policy" = "all"
                "monitors" = {
                  "tcp" = {
                    "type" = "TCP"
                  }
                }
              }
            }
          }
        }
        "monitoring" = {
          "success_policy" = "all"
          "monitors" = {
            "bad" = {
              "type" = "HTTP"
            }
          }
        }
      }
    }
  }
  expect_failures = [terraform_data.monitor_validation]
}

run "reject_port_from_other_group" {
  command = plan
  variables {
    cs_services = {
      "test" = {
        "environment" = "e2p"
        "stage"       = "prod"
        "cs_vip"      = "192.0.2.11"
        "local_site"  = "wi"
        "remote_site" = "mz"
        "portgroups" = {
          "portgroup001" = {
            "ports" = [443]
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
              "8443" = {
                "success_policy" = "all"
                "monitors" = {
                  "tcp" = {
                    "type" = "TCP"
                  }
                }
              }
            }
          }
          "portgroup002" = {
            "ports" = [8443]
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
            "tcp" = {
              "type" = "TCP"
            }
          }
        }
      }
    }
  }
  expect_failures = [terraform_data.monitor_validation]
}

run "reject_uncovered_other_group" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
            "monitoring_by_port" = {
              "443" = {
                "success_policy" = "all"
                "monitors" = {
                  "tcp" = {
                    "type" = "TCP"
                  }
                }
              }
              "8443" = {
                "success_policy" = "all"
                "monitors" = {
                  "tcp" = {
                    "type" = "TCP"
                  }
                }
              }
            }
          }
          "portgroup002" = {
            "ports" = [9443]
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
      }
    }
  }
  expect_failures = [terraform_data.monitor_validation]
}

run "name_override" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
            "tcp" = {
              "type" = "TCP"
            }
          }
        }
      }
    }
    monitor_name_overrides = {
      "be8a428e1e74a4f6baeaa25928eed06d1e22de82b580fb78e220eecce4c4ecdf" = "mon_name_pending"
    }
  }
  assert {
    condition     = contains(values(output.monitor_inventory.names), "mon_name_pending")
    error_message = "name_override"
  }
}

run "reject_name_collision" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
            "a" = {
              "type" = "TCP"
            }
            "b" = {
              "type"             = "TCP"
              "interval_seconds" = 10
            }
          }
        }
      }
    }
    monitor_name_overrides = {
      "be8a428e1e74a4f6baeaa25928eed06d1e22de82b580fb78e220eecce4c4ecdf" = "same"
      "fe50c840820be8ded6e881610178719ba2f2df48cdc95a237c92578fb69dbdef" = "same"
    }
  }
  expect_failures = [terraform_data.monitor_validation]
}

run "reject_legacy_name_collision" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
            "tcp" = {
              "type" = "TCP"
            }
          }
        }
      }
    }
    monitors = {
      "legacy_tcp" = {
        "type" = "TCP"
      }
    }
    monitor_name_overrides = {
      "be8a428e1e74a4f6baeaa25928eed06d1e22de82b580fb78e220eecce4c4ecdf" = "legacy_tcp"
    }
  }
  expect_failures = [terraform_data.monitor_validation]
}


run "override_policy_defaults_to_all" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
            "monitoring_by_port" = {
              "443" = {
                "monitors" = {
                  "first" = {
                    "type" = "TCP"
                  }
                  "second" = {
                    "type"             = "TCP"
                    "interval_seconds" = 10
                  }
                }
              }
            }
          }
        }
        "monitoring" = {
          "success_policy" = "any"
          "monitors" = {
            "tcp" = {
              "type" = "TCP"
            }
          }
        }
      }
    }
  }
  assert {
    condition     = output.monitor_inventory.thresholds["cs:test:portgroup001:443"] == 2 && output.monitor_inventory.thresholds["cs:test:portgroup001:8443"] == 1
    error_message = "Ein Override ohne Policy verwendet all, nicht die any-Policy des Services."
  }
}

run "existing_reference_only" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
            "reference" = {
              "existing_monitor" = "mon_xy"
            }
          }
        }
      }
    }
  }
  assert {
    condition     = length(citrixadc_lbmonitor.generated) == 0 && length(citrixadc_lbmonitor.monitor) == 0
    error_message = "existing_reference_only"
  }
  assert {
    condition     = output.monitor_inventory.unique_existing_monitors == 1 && output.monitor_inventory.local_bindings == 2 && output.monitor_inventory.remote_bindings == 2
    error_message = "existing_reference_only"
  }
  assert {
    condition     = alltrue([for item in citrixadc_servicegroup_lbmonitor_binding.local : item.monitorname == "mon_xy" && item.weight == 1])
    error_message = "existing_reference_only"
  }
  assert {
    condition     = output.monitor_inventory.thresholds["cs:test:portgroup001:443"] == 1
    error_message = "existing_reference_only"
  }
}

run "existing_alias_dedup" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
            "first" = {
              "existing_monitor" = "mon_xy"
            }
            "alias" = {
              "existing_monitor" = "mon_xy"
            }
          }
        }
      }
    }
  }
  assert {
    condition     = output.monitor_inventory.unique_existing_monitors == 1 && output.monitor_inventory.local_bindings == 2
    error_message = "existing_alias_dedup"
  }
  assert {
    condition     = output.monitor_inventory.thresholds["cs:test:portgroup001:443"] == 1
    error_message = "existing_alias_dedup"
  }
}

run "mixed_reference_and_generated" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
            "reference" = {
              "existing_monitor" = "mon_xy"
            }
            "generated" = {
              "type" = "TCP"
            }
          }
        }
      }
    }
  }
  assert {
    condition     = length(citrixadc_lbmonitor.generated) == 1 && output.monitor_inventory.unique_existing_monitors == 1
    error_message = "mixed_reference_and_generated"
  }
  assert {
    condition     = output.monitor_inventory.local_bindings == 4 && output.monitor_inventory.thresholds["cs:test:portgroup001:443"] == 2
    error_message = "mixed_reference_and_generated"
  }
}

run "mixed_any_policy" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
          "success_policy" = "any"
          "monitors" = {
            "reference" = {
              "existing_monitor" = "mon_xy"
            }
            "generated" = {
              "type" = "TCP"
            }
          }
        }
      }
    }
  }
  assert {
    condition     = output.monitor_inventory.thresholds["cs:test:portgroup001:443"] == 1
    error_message = "mixed_any_policy"
  }
}

run "existing_cross_service_dedup" {
  command = plan
  variables {
    cs_services = {
      "cs_test" = {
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
            "reference" = {
              "existing_monitor" = "mon_xy"
            }
          }
        }
      }
    }
    lb_services = {
      "lb_test" = {
        "environment" = "e2p"
        "stage"       = "prod"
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
            "reference" = {
              "existing_monitor" = "mon_xy"
            }
          }
        }
        "lb_vip" = "192.0.2.11"
      }
    }
  }
  assert {
    condition     = length(citrixadc_lbmonitor.generated) == 0 && output.monitor_inventory.unique_existing_monitors == 1 && output.monitor_inventory.local_bindings == 4
    error_message = "existing_cross_service_dedup"
  }
}

run "existing_port_override" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
            "monitoring_by_port" = {
              "443" = {
                "monitors" = {
                  "reference" = {
                    "existing_monitor" = "mon_xy"
                  }
                }
              }
            }
          }
        }
        "monitoring" = {
          "success_policy" = "all"
          "monitors" = {
            "generated" = {
              "type" = "TCP"
            }
          }
        }
      }
    }
  }
  assert {
    condition     = output.monitor_inventory.unique_monitors == 1 && output.monitor_inventory.unique_existing_monitors == 1 && output.monitor_inventory.local_bindings == 2
    error_message = "existing_port_override"
  }
  assert {
    condition     = length([for item in citrixadc_servicegroup_lbmonitor_binding.local : item if item.monitorname == "mon_xy"]) == 1
    error_message = "existing_port_override"
  }
}

run "existing_no_remote" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
            "remote_members" = []
          }
        }
        "monitoring" = {
          "success_policy" = "all"
          "monitors" = {
            "reference" = {
              "existing_monitor" = "mon_xy"
            }
          }
        }
      }
    }
  }
  assert {
    condition     = output.monitor_inventory.remote_bindings == 0
    error_message = "existing_no_remote"
  }
}

run "reject_existing_empty_name" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
            "reference" = {
              "existing_monitor" = ""
            }
          }
        }
      }
    }
  }
  expect_failures = [terraform_data.monitor_validation]
}

run "reject_existing_invalid_name" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
            "reference" = {
              "existing_monitor" = "bad name"
            }
          }
        }
      }
    }
  }
  expect_failures = [terraform_data.monitor_validation]
}

run "reject_existing_with_type" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
            "reference" = {
              "existing_monitor" = "mon_xy"
              "type"             = "TCP"
            }
          }
        }
      }
    }
  }
  expect_failures = [terraform_data.monitor_validation]
}

run "reject_existing_with_interval_seconds" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
            "reference" = {
              "existing_monitor" = "mon_xy"
              "interval_seconds" = 5
            }
          }
        }
      }
    }
  }
  expect_failures = [terraform_data.monitor_validation]
}

run "reject_existing_with_secure" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
            "reference" = {
              "existing_monitor" = "mon_xy"
              "secure"           = false
            }
          }
        }
      }
    }
  }
  expect_failures = [terraform_data.monitor_validation]
}

run "reject_existing_with_headers" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
            "reference" = {
              "existing_monitor" = "mon_xy"
              "headers"          = {}
            }
          }
        }
      }
    }
  }
  expect_failures = [terraform_data.monitor_validation]
}

run "reject_existing_with_response_codes" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
            "reference" = {
              "existing_monitor" = "mon_xy"
              "response_codes"   = []
            }
          }
        }
      }
    }
  }
  expect_failures = [terraform_data.monitor_validation]
}

run "reject_existing_with_send" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
            "reference" = {
              "existing_monitor" = "mon_xy"
              "send"             = "GET /"
            }
          }
        }
      }
    }
  }
  expect_failures = [terraform_data.monitor_validation]
}

run "reject_reference_to_legacy_managed_name" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
            "reference" = {
              "existing_monitor" = "mon_xy"
            }
          }
        }
      }
    }
    monitors = {
      "mon_xy" = {
        "type" = "TCP"
      }
    }
  }
  expect_failures = [terraform_data.monitor_validation]
}

run "reject_reference_to_generated_name" {
  command = plan
  variables {
    cs_services = {
      "test" = {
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
            "reference" = {
              "existing_monitor" = "mon_xy"
            }
            "generated" = {
              "type" = "TCP"
            }
          }
        }
      }
    }
    monitor_name_overrides = {
      "be8a428e1e74a4f6baeaa25928eed06d1e22de82b580fb78e220eecce4c4ecdf" = "mon_xy"
    }
  }
  expect_failures = [terraform_data.monitor_validation]
}

run "reject_monitor_without_reference_or_type" {
  command = plan
  variables {
    cs_services = {
      test = {
        stage       = "prod"
        environment = "e2p"
        cs_vip      = "192.0.2.11"
        local_site  = "wi"
        remote_site = "mz"
        monitoring  = { monitors = { incomplete = {} } }
        portgroups = {
          portgroup001 = {
            ports          = [443]
            local_members  = [{ server_name = "srv_one", server_ip = "198.51.100.10" }]
            remote_members = []
          }
        }
      }
    }
  }
  expect_failures = [terraform_data.monitor_validation]
}
