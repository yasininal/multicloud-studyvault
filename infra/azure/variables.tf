variable "entra_client_id" {
  type        = string
  description = "Microsoft Entra ID Application (client) ID"
}

variable "backend_image" {
  type        = string
  default     = "mcr.microsoft.com/azuredocs/containerapps-helloworld:latest"
  description = "Backend container image (GHCR)"
}