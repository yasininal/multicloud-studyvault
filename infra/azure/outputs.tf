output "backend_url" {
  value = "https://${azurerm_container_app.backend.ingress[0].fqdn}"
}

output "frontend_url" {
  value = "https://${azurerm_static_web_app.frontend.default_host_name}"
}

output "key_vault_name" {
  value = azurerm_key_vault.kv.name
}

output "swa_api_key" {
    value       = azurerm_static_web_app.frontend.api_key
    sensitive   = true
}