# Nimbus / RelixQ — C# and Google Cloud migration

This repository migrates the uploaded `nimbus-demo-lite` Python/AWS demonstration to C#/.NET 10 and Google Cloud Platform. It retains the original modern-vs-legacy security contrast and preserves the original AWS findings file as a reference. All records and credentials are synthetic. The intentionally weak legacy workload is for controlled scanning only; never reuse its credentials or TLS settings in production.

## What's included

- **C# applications:** ASP.NET Core Payment API, webhook receiver, unauthenticated synthetic Quick Export, and a legacy crypto/TLS client fixture.
- **GCP infrastructure:** Cloud Run, Artifact Registry, Cloud SQL for PostgreSQL 16, Cloud Storage with CMEK, Cloud KMS (AES-256, ECDSA P-256, RSA-2048 and ML-DSA-65), Secret Manager, Identity Platform, Compute Engine legacy host, firewall rules, HTTPS load balancer, Cloud CDN and optional billing budget.
- **Legacy demo:** nginx with TLS 1.0/1.1 and 3DES, RSA-1024/SHA-1 self-signed certificate, MySQL 5.7 and the original synthetic SQL rows. MySQL port 3306 exposure is disabled by default.
- **Automation:** `deploy.ps1`, `scripts/validate.ps1`, Dockerfiles, Cloud Build config (optional), Terraform and integration smoke-test script.
- **Ground truth:** `ground-truth/gcp-findings.csv` contains the GCP-specific scan answer key; `aws-original-findings.csv` preserves the original 32 AWS findings for traceability.

## Architecture

```text
Internet / partner
  ├─ Cloud Run: Payment API (.NET 10) ── Cloud SQL PostgreSQL 16
  │       ├─ Cloud KMS ECDSA P-256 signing (classical inventory)
  │       ├─ Cloud KMS ML-DSA-65 signing (PQC)
  │       ├─ Secret Manager (acquirer key)
  │       └─ Cloud Storage (CMEK settlement/export bucket)
  ├─ Cloud Run: Webhook Receiver (.NET 10) + HMAC-SHA256
  ├─ Cloud Run: Quick Export (.NET 10; public by design, synthetic data only)
  └─ Optional global HTTPS LB + Cloud CDN for static GCS objects
          └─ TLS 1.2+ MODERN policy; X25519MLKEM768 hybrid PQ key exchange enabled

Isolated VPC ── Compute Engine legacy VM
  ├─ nginx TLS 1.0/1.1 + 3DES + RSA-1024/SHA-1 cert on :8443
  └─ MySQL 5.7 on :3306 (firewall disabled unless explicitly enabled)
```

## Requirements

- GCP project with billing enabled and permission to enable APIs, create IAM roles, Cloud Run, Cloud SQL, Cloud KMS, Identity Platform, Compute Engine and load-balancer resources.
- Google Cloud CLI (`gcloud`), Terraform >= 1.6, .NET 10 SDK, Docker Desktop/Engine and PowerShell 7 or Windows PowerShell 5.1.
- For the HTTPS load balancer and CDN path routing: a DNS name you control. Set its A record to the `load_balancer_ip` Terraform output. Certificate provisioning can take time after DNS points to the address.
- The selected region must support Cloud SQL PostgreSQL 16 and Cloud KMS ML-DSA-65. The default is `asia-south1`; change `-Region` if a required service/algorithm is unavailable there.

## Configure and deploy (PowerShell)

Open PowerShell in the extracted repository:

```powershell
# Authenticate the user and ADC used by local validation.
gcloud auth login
gcloud auth application-default login

# Use a dedicated demo project. Replace the CIDR with the public IP that will run scans.
$env:GCP_PROJECT = "YOUR_GCP_PROJECT_ID"
$scanCidr = "YOUR.PUBLIC.IP.ADDRESS/32"

# Validate source, compile, run unit tests and validate Terraform.
.\deploy.ps1 validate -ProjectId $env:GCP_PROJECT -AllowedCidr $scanCidr

# Deploy Cloud Run + data + KMS + Identity Platform + isolated legacy VM.
.\deploy.ps1 deploy -ProjectId $env:GCP_PROJECT -Region asia-south1 -AllowedCidr $scanCidr

# Optional: configure a DNS name to create the global HTTPS load balancer and CDN route.
.\deploy.ps1 deploy -ProjectId $env:GCP_PROJECT -Region asia-south1 -AllowedCidr $scanCidr -DomainName "demo.example.com"

# Read Terraform outputs.
.\deploy.ps1 outputs -ProjectId $env:GCP_PROJECT

# Tear down after scanning.
.\deploy.ps1 destroy -ProjectId $env:GCP_PROJECT
```

The script creates `.state/terraform.tfstate` and `.state/terraform.tfvars`. Protect this folder: Terraform state contains infrastructure metadata and generated secret material. Do not commit `.state/` or `deploy.env`.

### Controlled legacy MySQL exposure

The legacy TLS endpoint is restricted to `allowed_cidr` (default is a non-routable documentation IP placeholder). MySQL exposure is disabled by default. Only during an approved scan, use:

```powershell
.\deploy.ps1 deploy -ProjectId $env:GCP_PROJECT -AllowedCidr "YOUR.PUBLIC.IP/32" -EnableLegacyExposure
```

Do not set `allowed_cidr` to `0.0.0.0/0`. Turn exposure off or destroy the stack immediately after scanning. The legacy VM's startup metadata deliberately contains a synthetic MySQL password to preserve the original scanner finding.

## Local development

```powershell
dotnet restore .\Nimbus.sln
dotnet build .\Nimbus.sln -c Release
dotnet test .\Nimbus.sln -c Release

$env:ACQUIRER_KEY = "local-synthetic-key"
dotnet run --project .\src\Nimbus.PaymentApi
```

For local Payment API calls, use Google ADC if you want to exercise Cloud KMS/Secret Manager. Without GCP configuration, the checkout endpoint deliberately fails if no local `ACQUIRER_KEY` is provided; it does not silently invent a key. To run the webhook locally set `WEBHOOK_SECRET` to a synthetic secret. The legacy console fixture only attempts a TLS connection when `NIMBUS_LEGACY_CONNECT=1` is set.

## API endpoints

| Service | Method | Path | Purpose |
|---|---|---|---|
| Payment API | GET | `/health` | Health check |
| Payment API | GET | `/crypto` | Algorithm and key inventory |
| Payment API | GET/POST | `/checkout` | Create synthetic transaction, HMAC and KMS signatures |
| Payment API | GET | `/secure/whoami` | Firebase Identity Platform JWT validation example |
| Webhook | POST | `/webhooks/partner` | Verify `X-Nimbus-Signature` as hex HMAC-SHA256 of raw body |
| Quick Export | GET | `/` | Public synthetic merchant export (intentional finding) |

## PQC implementation notes

- Cloud KMS creates a **PQ_SIGN_ML_DSA_65** asymmetric signing key. The Payment API calls `asymmetricSign` using raw message data for pure ML-DSA. The private key remains in Cloud KMS.
- A separate ECDSA P-256 key is retained so RelixQ can inventory and compare a classical quantum-vulnerable signature algorithm with ML-DSA.
- When a domain is configured, the global HTTPS load balancer SSL policy enables **X25519MLKEM768**, the supported hybrid TLS key exchange that combines X25519 and ML-KEM-768. It protects the client-to-load-balancer TLS handshake; it does not change the backend connection's crypto by itself.
- ML-DSA signatures and hybrid ML-KEM TLS key exchange are different controls: the former is post-quantum digital signing; the latter is post-quantum key establishment.

## Migration differences from AWS

| Original AWS resource | GCP implementation | Notes |
|---|---|---|
| EC2 host | Compute Engine VM | Hosts the isolated legacy TLS/MySQL demo |
| Lambda payment/webhook/export | Cloud Run services | ASP.NET Core / .NET 10 |
| RDS PostgreSQL 16 | Cloud SQL PostgreSQL 16 | CMEK, private service networking, encrypted connections |
| S3 | Cloud Storage | CMEK, uniform bucket access, public access prevention |
| DynamoDB payment token table | Cloud SQL `payment_tokens` table | SQL ledger/token metadata rather than NoSQL |
| KMS | Cloud KMS | AES-256, RSA-2048, ECDSA P-256, ML-DSA-65 |
| Secrets Manager / SSM | Secret Manager | Secrets read using service identity |
| Cognito | Identity Platform | Firebase ID token issuer/audience validation example |
| CloudFront | Cloud CDN + HTTPS LB | CDN is for static GCS objects; API uses serverless NEG |
| AWS Budget | Cloud Billing Budget | Created only if `billing_account_id` is supplied |

Google Cloud automatically encrypts persistent disks at rest using Google-managed keys. The original plaintext EBS disk finding cannot be reproduced as a genuinely unencrypted GCE disk; the GCP ground truth documents this platform difference instead of falsely claiming the disk is plaintext.

## Validation status / caveats

The archive was generated from the uploaded source and the code/infrastructure was statically reviewed. This execution environment did **not** have the .NET SDK, Terraform or Docker installed, so no successful compilation, `terraform validate`, container build, GCP deployment or live integration test can be claimed. Run `.\deploy.ps1 validate` in an environment with the prerequisites before deploying. The generated scripts perform these checks before deployment.

Before production use, replace demo defaults, add formal threat modelling and key rotation, restrict Cloud Run ingress/authentication, configure Identity Platform authorized domains and clients, add Cloud SQL maintenance windows/HA/backup retention, verify the Cloud SQL/Storage CMEK service-agent permissions, configure DNS/certificate readiness, add monitoring/alerting, and remove all legacy services. Quick Export and the legacy endpoints are intentionally vulnerable and should never contain real data.
