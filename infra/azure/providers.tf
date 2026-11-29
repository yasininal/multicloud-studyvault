terraform {
  required_version = ">= 1.10.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }

  backend "s3" {
    bucket       = "yasintahainal-tfstate-2026"
    key          = "azure/terraform.tfstate"
    region       = "eu-north-1"
    encrypt      = true
    use_lockfile = true
  }
}

provider "azurerm" {
  features {
    key_vault {
      purge_soft_delete_on_destroy    = true
      recover_soft_deleted_key_vaults = true
    }
  }
}

# AWS stack'inin çıktılarını (bucket, tablo, anahtarlar) doğrudan remote state'ten oku
data "terraform_remote_state" "aws" {
  backend = "s3"
  config = {
    bucket = "yasintahainal-tfstate-2026"
    key    = "aws/terraform.tfstate"
    region = "eu-north-1"
  }
}

data "azurerm_client_config" "current" {}