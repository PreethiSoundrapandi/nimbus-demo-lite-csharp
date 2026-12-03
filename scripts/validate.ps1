$ErrorActionPreference='Stop'
$Root=Split-Path -Parent $PSScriptRoot
Push-Location $Root
try {
  dotnet restore Nimbus.sln
  if ($LASTEXITCODE -ne 0) { throw 'restore failed' }
  dotnet build Nimbus.sln -c Release --no-restore
  if ($LASTEXITCODE -ne 0) { throw 'build failed' }
  dotnet test Nimbus.sln -c Release --no-build
  if ($LASTEXITCODE -ne 0) { throw 'tests failed' }
  terraform -chdir=infra fmt -recursive
  if ($LASTEXITCODE -ne 0) { throw 'terraform fmt failed' }
  terraform -chdir=infra init -backend=false
  if ($LASTEXITCODE -ne 0) { throw 'terraform init failed' }
  terraform -chdir=infra validate
  if ($LASTEXITCODE -ne 0) { throw 'terraform validate failed' }
} finally { Pop-Location }
