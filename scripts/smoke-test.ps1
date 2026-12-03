[CmdletBinding()]
param(
  [Parameter(Mandatory=$true)][string]$PaymentUrl,
  [Parameter(Mandatory=$true)][string]$WebhookUrl,
  [Parameter(Mandatory=$true)][string]$ExportUrl,
  [string]$WebhookSecret=$env:NIMBUS_WEBHOOK_SECRET,
  [string]$IdentityToken=$env:NIMBUS_ID_TOKEN
)
$ErrorActionPreference='Stop'
function Check([string]$Name,[scriptblock]$Action) {
  try { $result=& $Action; Write-Host "PASS $Name" -ForegroundColor Green; return $result }
  catch { Write-Host "FAIL $Name : $_" -ForegroundColor Red; throw }
}
Check 'payment health' { Invoke-RestMethod "$PaymentUrl/health" | Out-Null }
Check 'payment crypto inventory' { Invoke-RestMethod "$PaymentUrl/crypto" | Out-Null }
Check 'payment checkout' { Invoke-RestMethod -Method Post -Uri "$PaymentUrl/checkout" -ContentType 'application/json' -Body '{"merchant_id":"MRC-1001","amount_usd":42.50}' | Out-Null }
Check 'quick export public endpoint' { Invoke-RestMethod $ExportUrl | Out-Null }
if (-not [string]::IsNullOrWhiteSpace($WebhookSecret)) {
  $payload='{"event_id":"SMOKE-001","event_type":"payment.settled","data_class":"SYNTHETIC"}'
  $hmac=[System.Security.Cryptography.HMACSHA256]::new([System.Text.Encoding]::UTF8.GetBytes($WebhookSecret))
  try { $signature=[Convert]::ToHexString($hmac.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($payload))).ToLowerInvariant() }
  finally { $hmac.Dispose() }
  Check 'webhook HMAC acceptance' { Invoke-RestMethod -Method Post -Uri $WebhookUrl -Headers @{ 'X-Nimbus-Signature'=$signature } -ContentType 'application/json' -Body $payload | Out-Null }
} else { Write-Warning 'Set NIMBUS_WEBHOOK_SECRET to run webhook signature integration test.' }
if (-not [string]::IsNullOrWhiteSpace($IdentityToken)) {
  Check 'Identity Platform JWT validation' { Invoke-RestMethod "$PaymentUrl/secure/whoami" -Headers @{ Authorization="Bearer $IdentityToken" } | Out-Null }
} else { Write-Warning 'Set NIMBUS_ID_TOKEN to run authenticated Identity Platform integration test.' }
Write-Host 'Smoke test run completed.' -ForegroundColor Green
