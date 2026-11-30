param(
  [ValidateSet('Status', 'Backend', 'Admin', 'Flutter')]
  [string]$Service = 'Status'
)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$services = @(
  @{ Name = 'Backend'; Port = 3000; Url = 'http://127.0.0.1:3000' },
  @{ Name = 'Admin'; Port = 5173; Url = 'http://127.0.0.1:5173' },
  @{ Name = 'Flutter'; Port = 8080; Url = 'http://localhost:8080' }
)
# Inspect listeners only. Never kill processes, clear browser storage or change ports.
$listeners = [System.Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners()
if ($Service -eq 'Status') {
  $services | ForEach-Object {
    [pscustomobject]@{
      Service = $_.Name
      Port = $_.Port
      State = $(if ($listeners.Port -contains $_.Port) { 'LISTENING (check existing terminal)' } else { 'STOPPED' })
      URL = $_.Url
    }
  } | Format-Table -AutoSize
  exit 0
}
$target = $services | Where-Object { $_.Name -eq $Service }
if ($listeners.Port -contains $target.Port) {
  Write-Host "$Service port $($target.Port) is already in use."
  Write-Host "Try the existing application at $($target.Url)."
  Write-Host 'To restart, press Ctrl+C in its original terminal, then run this command again.'
  Write-Host 'No process was stopped. See README for identifying an unknown port owner.'
  exit 1
}
Push-Location -LiteralPath $projectRoot
try {
  switch ($Service) {
    'Backend' { & npm run dev --prefix backend }
    'Admin' { & npm run dev --prefix admin }
    'Flutter' { & powershell -NoProfile -File (Join-Path $PSScriptRoot 'run_flutter.ps1') -Device edge -WebPort 8080 }
  }
  if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
} finally {
  Pop-Location
}
