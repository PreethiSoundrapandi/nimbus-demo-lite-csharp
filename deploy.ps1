[CmdletBinding()]
param(
  [ValidateSet('preflight','build','validate','plan','deploy','outputs','destroy')][string]$Action='preflight',
  [string]$ProjectId=$env:GCP_PROJECT,
  [string]$Region='asia-south1',
  [string]$DomainName='',
  [string]$AllowedCidr='203.0.113.10/32',
  [string]$BillingAccountId='',
  [switch]$EnableLegacyExposure,
  [switch]$Yes
)
$ErrorActionPreference='Stop'
$Root=$PSScriptRoot; $Infra=Join-Path $Root 'infra'; $State=Join-Path $Root '.state'
New-Item -ItemType Directory -Force -Path $State | Out-Null
function Require([string]$Name) { if (-not (Get-Command $Name -ErrorAction SilentlyContinue)) { throw "Required executable '$Name' not found on PATH." } }
function Invoke-Terraform([string[]]$TerraformArgs) { & terraform -chdir="$Infra" @TerraformArgs; if ($LASTEXITCODE -ne 0) { throw "terraform failed ($LASTEXITCODE)" } }
function Write-TfVars {
  $prefix='nimbus-demo'
  $domain=$DomainName.Replace('\\','\\\\').Replace('"','\"')
  $cidr=$AllowedCidr.Replace('\\','\\\\').Replace('"','\"')
  @("project_id = `"$ProjectId`"", "region = `"$Region`"", "name_prefix = `"$prefix`"", "domain_name = `"$domain`"", "allowed_cidr = `"$cidr`"", "enable_legacy_exposure = $($EnableLegacyExposure.IsPresent.ToString().ToLower())", "billing_account_id = `"$BillingAccountId`"") | Set-Content -Encoding utf8 (Join-Path $State 'terraform.tfvars')
}
function Preflight {
  Require 'gcloud'; Require 'terraform'
  if ([string]::IsNullOrWhiteSpace($ProjectId)) { throw 'Set -ProjectId or GCP_PROJECT to your dedicated GCP project ID.' }
  & gcloud auth list --filter=status:ACTIVE --format='value(account)'
  if ($LASTEXITCODE -ne 0) { throw 'gcloud authentication missing. Run gcloud auth login.' }
  & gcloud projects describe $ProjectId --format='value(projectId)'
  if ($LASTEXITCODE -ne 0) { throw "Cannot access project $ProjectId." }
  Write-TfVars
  Write-Host "Preflight passed for project $ProjectId in $Region" -ForegroundColor Green
}
function Validate {
  Require 'dotnet'; Require 'terraform'
  Push-Location $Root
  try { dotnet restore Nimbus.sln; if ($LASTEXITCODE -ne 0) { throw 'dotnet restore failed' }; dotnet build Nimbus.sln -c Release --no-restore; if ($LASTEXITCODE -ne 0) { throw 'dotnet build failed' }; dotnet test Nimbus.sln -c Release --no-build; if ($LASTEXITCODE -ne 0) { throw 'dotnet test failed' } } finally { Pop-Location }
  Invoke-Terraform @('fmt','-recursive')
  Invoke-Terraform @('init','-reconfigure',"-backend-config=path=$State/terraform.tfstate",'-input=false')
  Invoke-Terraform @('validate')
}

function Build-Images {
  Require 'gcloud'
  $ErrorActionPreference = 'Continue'
  $repo = 'nimbus-demo-images'

  & gcloud services enable artifactregistry.googleapis.com cloudbuild.googleapis.com --project $ProjectId
  if ($LASTEXITCODE -ne 0) {
    throw 'Could not enable Artifact Registry / Cloud Build APIs.'
  }

  & gcloud artifacts repositories describe $repo --location $Region --project $ProjectId *> $null
  if ($LASTEXITCODE -ne 0) {
    & gcloud artifacts repositories create $repo --repository-format=docker --location=$Region --project=$ProjectId --description='Nimbus .NET demo images'
    if ($LASTEXITCODE -ne 0) {
      throw 'Artifact Registry repository creation failed.'
    }
  }

  $services = @(
    @{ name = 'payment'; dockerfile = 'src/Nimbus.PaymentApi/Dockerfile' },
    @{ name = 'webhook'; dockerfile = 'src/Nimbus.WebhookReceiver/Dockerfile' },
    @{ name = 'export'; dockerfile = 'src/Nimbus.QuickExport/Dockerfile' }
  )

  foreach ($service in $services) {
    $image = "$Region-docker.pkg.dev/$ProjectId/$repo/$($service.name):latest"

    $config = @"
steps:
- name: 'gcr.io/cloud-builders/docker'
  args: ['build', '-f', '$($service.dockerfile)', '-t', '$image', '.']
images:
- '$image'
"@

    $configPath = Join-Path $State "cloudbuild-$($service.name).yaml"
    Set-Content -Path $configPath -Value $config -Encoding utf8

    Write-Host "Submitting Cloud Build for $($service.name)..."

    & gcloud builds submit $Root "--config=$configPath" "--region=$Region" "--project=$ProjectId"

    if ($LASTEXITCODE -ne 0) {
      throw "Cloud Build failed for $($service.name)."
    }
  }
}

function Deploy {
  Preflight
  Validate
  if (-not $Yes) { $confirm=Read-Host "Deploy Nimbus into GCP project '$ProjectId'? Type DEPLOY"; if ($confirm -cne 'DEPLOY') { throw 'Deployment cancelled.' } }
  Invoke-Terraform @('init','-reconfigure',"-backend-config=path=$State/terraform.tfstate",'-input=false')
  # Bootstrap APIs and Artifact Registry before building service images.
  Invoke-Terraform @('apply','-target=google_artifact_registry_repository.containers','-auto-approve',"-var-file=$(Join-Path $State 'terraform.tfvars')")
  Build-Images
  Invoke-Terraform @('apply','-auto-approve',"-var-file=$(Join-Path $State 'terraform.tfvars')")
  Invoke-Terraform @('output')
}
function Destroy {
  Preflight
  if (-not $Yes) { $confirm=Read-Host "Destroy all Nimbus resources in '$ProjectId'? Type DESTROY"; if ($confirm -cne 'DESTROY') { throw 'Destroy cancelled.' } }
  Invoke-Terraform @('init','-reconfigure',"-backend-config=path=$State/terraform.tfstate",'-input=false')
  Invoke-Terraform @('destroy','-auto-approve',"-var-file=$(Join-Path $State 'terraform.tfvars')")
}
switch ($Action) {
  'preflight' { Preflight }
  'validate' { Preflight; Validate }
  'build' { Preflight; Invoke-Terraform @('init','-reconfigure',"-backend-config=path=$State/terraform.tfstate",'-input=false'); Invoke-Terraform @('apply','-target=google_artifact_registry_repository.containers','-auto-approve',"-var-file=$(Join-Path $State 'terraform.tfvars')"); Build-Images }
  'plan' {
    Preflight
    Invoke-Terraform @('init','-reconfigure',"-backend-config=path=$State/terraform.tfstate",'-input=false')
    $varsFile = Join-Path $State 'terraform.tfvars'
    $planFile = Join-Path $State 'nimbus-deployment.tfplan'
    Invoke-Terraform @('plan', "-var-file=$varsFile", "-out=$planFile")
}
  'deploy' { Deploy }
  'outputs' { Preflight; Invoke-Terraform @('output') }
  'destroy' { Destroy }
}
