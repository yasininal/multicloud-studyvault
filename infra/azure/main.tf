# 1. Resource Group
resource "azurerm_resource_group" "rg" {
  name     = "StudyVault-TermProject-RG"
  location = "swedencentral"
}

# 2. Azure Key Vault (Tüm gizli anahtarlar burada)
resource "azurerm_key_vault" "kv" {
  name                       = "kv-studyvault-yasin26" # Global olarak benzersiz olmalı (max 24 karakter)
  location                   = azurerm_resource_group.rg.location
  resource_group_name        = azurerm_resource_group.rg.name
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  sku_name                   = "standard"
  rbac_authorization_enabled = true
  soft_delete_retention_days = 7
  purge_protection_enabled   = false
}

# Terraform'u çalıştıran hesaba Key Vault'a secret yazma yetkisi
resource "azurerm_role_assignment" "kv_admin" {
  scope                = azurerm_key_vault.kv.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = data.azurerm_client_config.current.object_id
}

# AWS anahtarlarını Key Vault'a otomatik yaz
resource "azurerm_key_vault_secret" "aws_access_key" {
  name         = "aws-access-key-id"
  value        = data.terraform_remote_state.aws.outputs.azure_backend_access_key_id
  key_vault_id = azurerm_key_vault.kv.id
  depends_on   = [azurerm_role_assignment.kv_admin]
}

resource "azurerm_key_vault_secret" "aws_secret_key" {
  name         = "aws-secret-access-key"
  value        = data.terraform_remote_state.aws.outputs.azure_backend_secret_access_key
  key_vault_id = azurerm_key_vault.kv.id
  depends_on   = [azurerm_role_assignment.kv_admin]
}

# 3. Backend için User Assigned Managed Identity
resource "azurerm_user_assigned_identity" "backend_id" {
  name                = "id-studyvault-backend"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
}

# Backend kimliğine Key Vault'tan secret okuma yetkisi
resource "azurerm_role_assignment" "backend_kv_reader" {
  scope                = azurerm_key_vault.kv.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.backend_id.principal_id
}

# 4. Azure Container Apps (Scale-to-zero Backend API)
resource "azurerm_log_analytics_workspace" "logs" {
  name                = "law-studyvault-yasin26"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  sku                 = "PerGB2018"
  retention_in_days   = 30
}

resource "azurerm_container_app_environment" "env" {
  name                       = "cae-studyvault"
  location                   = azurerm_resource_group.rg.location
  resource_group_name        = azurerm_resource_group.rg.name
  log_analytics_workspace_id = azurerm_log_analytics_workspace.logs.id
}

resource "azurerm_container_app" "backend" {
  name                         = "ca-studyvault-backend"
  container_app_environment_id = azurerm_container_app_environment.env.id
  resource_group_name          = azurerm_resource_group.rg.name
  revision_mode                = "Single"

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.backend_id.id]
  }

  secret {
    name                = "aws-access-key-id"
    key_vault_secret_id = azurerm_key_vault_secret.aws_access_key.versionless_id
    identity            = azurerm_user_assigned_identity.backend_id.id
  }

  secret {
    name                = "aws-secret-access-key"
    key_vault_secret_id = azurerm_key_vault_secret.aws_secret_key.versionless_id
    identity            = azurerm_user_assigned_identity.backend_id.id
  }

  template {
    min_replicas = 0
    max_replicas = 2

    container {
      name   = "backend"
      image  = "var.backend_image"
      cpu    = 0.25
      memory = "0.5Gi"

      env {
        name = "ENTRA_CLIENT_ID"
        value = var.entra_client_id
      }

      env {
        name  = "AWS_REGION"
        value = data.terraform_remote_state.aws.outputs.aws_region
      }
      env {
        name  = "S3_BUCKET_NAME"
        value = data.terraform_remote_state.aws.outputs.s3_bucket_name
      }
      env {
        name  = "DYNAMODB_TABLE"
        value = data.terraform_remote_state.aws.outputs.dynamodb_table_name
      }
      env {
        name        = "AWS_ACCESS_KEY_ID"
        secret_name = "aws-access-key-id"
      }
      env {
        name        = "AWS_SECRET_ACCESS_KEY"
        secret_name = "aws-secret-access-key"
      }
    }
  }

  ingress {
    external_enabled = true
    target_port      = 80
    traffic_weight {
      percentage      = 100
      latest_revision = true
    }
  }

  depends_on = [azurerm_role_assignment.backend_kv_reader]
}

# 5. Azure Static Web App (Free Tier Frontend)
resource "azurerm_static_web_app" "frontend" {
  name                = "swa-studyvault-yasin26"
  resource_group_name = azurerm_resource_group.rg.name
  location            = "eastus2"
  sku_tier            = "Free"
  sku_size            = "Free"
}