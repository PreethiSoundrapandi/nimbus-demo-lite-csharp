# Original source-to-C# / GCP mapping

| Original file/resource | Migrated file/resource | Migration behavior |
|---|---|---|
| `apps/payment-api/app.py` | `src/Nimbus.PaymentApi/Program.cs` | Minimal API, checkout JSON, SHA-256, HMAC-SHA256, KMS ECDSA and ML-DSA signatures, Cloud SQL token persistence |
| `apps/webhooks/webhook_receiver.py` | `src/Nimbus.WebhookReceiver/Program.cs` | Raw-body HMAC-SHA256 verification and constant-time comparison; secret read from Secret Manager |
| `apps/webhooks/quick_export.py` | `src/Nimbus.QuickExport/Program.cs` | Synthetic merchant export; deliberately public to preserve the original unauthenticated endpoint finding |
| `apps/legacy-core/legacy_client.py` | `src/Nimbus.LegacyCore/Program.cs` | MD5, SHA-1, TLS 1.0/1.1 and accept-any-certificate legacy scan fixture; connection is opt-in |
| `apps/legacy-core/mysql-seed.sql` | `legacy/mysql-seed.sql` | Preserved synthetic MD5 PIN and 3DES card-vault rows |
| `apps/legacy-core/nginx-legacy.conf` | `legacy/nginx-legacy.conf`, `legacy/startup.sh.tftpl` | Reproduced on an isolated Compute Engine VM with old nginx, weak certificate and legacy TLS policy |
| `apps/payment-api/nginx-modern.conf` | `legacy/nginx-modern.conf` (reference) | Original modern TLS config retained for comparison; Cloud Run / GCP load balancer terminates public TLS in the migrated deployment |
| `infra/network.tf` | `infra/main.tf`, `infra/legacy.tf` | Custom VPC, subnet, private service networking and source-restricted legacy firewall rules |
| `infra/kms.tf` | `infra/security-data.tf` | Cloud KMS AES-256, RSA-2048, ECDSA P-256 and ML-DSA-65 keys |
| `infra/secrets.tf` | `infra/security-data.tf`, `infra/identity-run.tf` | Secret Manager and per-secret service-account access |
| `infra/data.tf` | `infra/security-data.tf` | Cloud SQL PostgreSQL 16, CMEK Cloud Storage bucket and settlement fixture; payment token data moved from DynamoDB to SQL |
| `infra/identity.tf` | `infra/identity-run.tf` | Identity Platform email/password sign-in config and Firebase ID-token validation sample |
| `infra/serverless.tf` | `infra/identity-run.tf` | Three Cloud Run services; public invoker retained where needed to preserve original behavior |
| `infra/edge.tf` | `infra/edge.tf` | Optional HTTPS load balancer, managed certificate, modern SSL policy, PQ hybrid TLS, and Cloud CDN for static GCS objects |
| `infra/compute.tf` | `infra/legacy.tf`, `legacy/startup.sh.tftpl` | Compute Engine legacy VM; GCE disks are always encrypted at rest by Google, so plaintext EBS cannot be duplicated |
| `infra/budget.tf` | `infra/budget.tf` | Optional Cloud Billing Budget when a billing account ID is supplied |
| `deploy.ps1` / `deploy.sh` | `deploy.ps1` / `deploy.sh` | GCP preflight, .NET/Terraform validation, Artifact Registry image build/push, Terraform deploy/output/destroy |
| `ground-truth/findings.csv` | `ground-truth/gcp-findings.csv` | 32 GCP-specific findings; original AWS answer key retained as `aws-original-findings.csv` |

The migration intentionally does not claim byte-for-byte identical JSON serialization or HMAC output compared with Python's default `json.dumps` formatting. The C# implementation signs its own canonical serialized transaction body consistently. The original findings are preserved as a historical answer key; use the GCP findings for GCP scans.
