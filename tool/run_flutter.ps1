param(
  [string]$Device = 'edge',
  [int]$WebPort = 8080,
  [string]$ApiBaseUrl,
  [switch]$PrepareOnly
)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
Push-Location -LiteralPath $projectRoot
try {
  if (-not $PrepareOnly -and $Device -in @('edge', 'chrome', 'web-server')) {
    $listeners = [System.Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners()
    if ($listeners.Port -contains $WebPort) {
      throw "Flutter port $WebPort is already in use. Open http://localhost:$WebPort or press Ctrl+C in the original Flutter terminal before restarting. No process was stopped."
    }
  }
  if (-not $ApiBaseUrl) {
    if ($Device -like 'emulator-*') { $ApiBaseUrl = 'http://10.0.2.2:3000' }
    elseif ($Device -in @('edge', 'chrome', 'web-server', 'windows')) { $ApiBaseUrl = 'http://localhost:3000' }
    else { throw 'Specify -ApiBaseUrl reachable from this device (LAN IP or HTTPS).' }
  }
  & dart tool/flutter_dev_config.dart "--api-base-url=$ApiBaseUrl"
  if ($LASTEXITCODE -ne 0) { throw 'Flutter public configuration is not ready.' }
  if (-not $PrepareOnly) {
    $flutterArgs = @('run', '-d', $Device, '--dart-define-from-file=.dart_tool/flutter_dev.public.json')
    if ($Device -in @('edge', 'chrome', 'web-server')) {
      $flutterArgs += @('--web-port', "$WebPort", '--web-hostname', 'localhost', '--no-web-resources-cdn')
    }
    & flutter @flutterArgs
    if ($LASTEXITCODE -ne 0) { throw 'Flutter stopped with an error. Check the output above.' }
  }
} finally {
  Pop-Location
}
