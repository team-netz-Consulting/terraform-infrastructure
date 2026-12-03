# Datei        : provider.tf
# Dateiversion : 2026.10.12.1342

terraform {
  required_version = ">= 1.9.0"
  required_providers {
    citrixadc = {
      source  = "citrix/citrixadc"
      version = "~> 2.1"
    }
  }
}

provider "citrixadc" {
  endpoint             = var.netscaler_endpoint
  username             = var.netscaler_username
  password             = var.netscaler_password
  insecure_skip_verify = true
}
