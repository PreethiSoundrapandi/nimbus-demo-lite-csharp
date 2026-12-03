# Validation report for this generated archive

**Source inspected:** uploaded `nimbus-demo-lite-main (1).zip`.

## Checks performed in the archive-generation environment

| Check | Result |
|---|---|
| Original ZIP listing and application/Terraform source inspection | PASS |
| GCP ground-truth CSV parse (32 rows, 9 columns) | PASS |
| C# project-file XML parse | PASS |
| Terraform lexical check (balanced braces/quoted strings) | PASS |
| `deploy.sh` shell syntax (`bash -n`) | PASS |
| Legacy VM startup template shell syntax (`bash -n`) | PASS |
| Confirm no `.py` application files remain in converted source tree | PASS |

## Checks not executable in this environment

The environment did not contain `dotnet`, `terraform`, `docker`, or `pwsh`. Therefore the following are **not verified** and must be run on the deployment workstation:

- `dotnet restore`, `dotnet build`, and `dotnet test`.
- `terraform fmt` and `terraform validate` against the selected Google provider version.
- Docker builds and Artifact Registry pushes.
- GCP API enablement, IAM bindings, Cloud SQL CMEK, Identity Platform, Cloud CDN certificate readiness, and live deployment.
- API/webhook/Identity Platform/Cloud SQL integration smoke tests.

Run `.\deploy.ps1 validate` from PowerShell after installing .NET 10 and Terraform. Then deploy to a dedicated, billing-enabled GCP project and run `scripts/smoke-test.ps1` with the generated service URLs. The archive does not claim a successful build or deployment.
