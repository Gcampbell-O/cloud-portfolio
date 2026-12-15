# ---------- 1. Settings: which Terraform and which providers (plugins) ----------
terraform {
  required_version = ">= 1.6"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm" # the plugin that talks to Azure
      version = "~> 4.0"
    }
    random = {
      source  = "hashicorp/random" # makes a random suffix for a unique name
      version = "~> 3.6"
    }
  }
}

# ---------- 2. Provider: connect to Azure ----------
# Signs in with your existing Azure CLI login (az login).
# The subscription comes from the ARM_SUBSCRIPTION_ID environment variable,
# so no subscription ID is written in this file.
provider "azurerm" {
  features {}
}

# ---------- 3. Input variable ----------
variable "location" {
  type    = string
  default = "centralus"
}

# ---------- 4. Resources: what should exist ----------
resource "random_string" "suffix" {
  length  = 6
  upper   = false
  special = false
}

resource "azurerm_resource_group" "rg" {
  name     = "rg-tf-intro"
  location = var.location

  tags = {
    project = "terraform-intro"
    env     = "lab"
  }
}

resource "azurerm_storage_account" "st" {
  name                = "sttfintro${random_string.suffix.result}" # must be globally unique
  resource_group_name = azurerm_resource_group.rg.name               # a reference: Terraform builds the RG first
  location            = azurerm_resource_group.rg.location

  account_tier             = "Standard"
  account_replication_type = "LRS"

  # Secure settings
  https_traffic_only_enabled      = true
  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false

  tags = azurerm_resource_group.rg.tags
}

# ---------- 5. Output: print a value after apply ----------
output "storage_account_name" {
  value = azurerm_storage_account.st.name
}
