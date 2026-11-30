# StudyVault — Multi-Cloud File Archive (Azure + AWS)

StudyVault is a serverless, scale-to-zero, multi-cloud file archive built with **Terraform**, **GitHub Actions (OIDC)**, **Microsoft Azure**, and **Amazon Web Services (AWS)**.

## Architecture

* **Frontend:** Azure Static Web Apps (`app/frontend/index.html`) with MSAL.js authentication and Google Analytics 4 (`upload_file` custom event).
* **Authentication:** Microsoft Entra ID (SPA + JWT verification via JWKS on the backend).
* **Backend API:** Node.js (Express) running on **Azure Container Apps** (scales to zero when idle), packaged via GitHub Container Registry (`ghcr.io`).
* **Secrets Management:** Azure Key Vault (RBAC-enabled) storing AWS IAM credentials injected securely into Container Apps.
* **Storage & Database:** Private **AWS S3** bucket (direct browser upload/download via Presigned URLs) and **AWS DynamoDB** (on-demand metadata storage).
* **Event-Driven Processing:** **AWS Lambda** triggered automatically on S3 `ObjectCreated` events to update file size and status (`PENDING` -> `PROCESSED`) in DynamoDB.

## Infrastructure as Code & CI/CD

* **Remote State:** Terraform state is stored remotely in AWS S3 (`yasintahainal-tfstate-2026`).
* **Passwordless OIDC:** GitHub Actions authenticates to both AWS IAM and Azure Entra ID using OpenID Connect (no long-lived cloud keys in the repository).
* **Pipelines:**
  * `.github/workflows/pr-plan.yml`: Runs syntax checks and `terraform plan` for both AWS and Azure on every Pull Request to `main`.
  * `.github/workflows/deploy.yml`: Builds and pushes the backend Docker image to GHCR, runs `terraform apply` on AWS and Azure, and deploys the frontend to Azure Static Web Apps on merge to `main`.

## Manual Configuration Note

* **Microsoft Entra ID App Registration (`StudyVault-App`):** Created manually via Azure Portal due to tenant-level directory permissions. The resulting `ENTRA_CLIENT_ID` is passed securely to Terraform via GitHub Secrets.
* **Cost Control:** Both AWS and Azure accounts are configured with $5 budget alerts and rely strictly on Free Tier / scale-to-zero services ($0 operational cost).