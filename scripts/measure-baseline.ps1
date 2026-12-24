# Surf baseline memory capture (Windows). Zero dependencies: Windows PowerShell 5.1+ or pwsh.
#
#   powershell -ExecutionPolicy Bypass -File scripts\measure-baseline.ps1
#   powershell -ExecutionPolicy Bypass -File scripts\measure-baseline.ps1 -Json
#   powershell -ExecutionPolicy Bypass -File scripts\measure-baseline.ps1 -List
#
# Counts Surf.exe processes (main, renderer, GPU, utility, crashpad) plus surf-backend.exe.
# WorkingSet64 is the Windows equivalent of RSS.
# Run it with Surf open and settled, before Phase 1/3 changes.
[CmdletBinding()]
param(
  [switch]$Json,
  [switch]$List
)

$cim = Get-CimInstance Win32_Process | Where-Object { $_.Name -match '^(Surf.*|surf-backend.*)\.exe$' }

$rows = @(foreach ($p in $cim) {
  $gp = Get-Process -Id $p.ProcessId -ErrorAction SilentlyContinue
  if (-not $gp) { continue }
  $ws = [int64]$gp.WorkingSet64
  $kind = if ($p.Name -like 'surf-backend*') { 'backend' } else { 'app' }
  [pscustomobject]@{ PID = $p.ProcessId; RSS_MiB = [math]::Round($ws / 1MB, 1); Bytes = $ws; Kind = $kind; Name = $p.Name; Path = $p.ExecutablePath }
}) | Sort-Object Bytes -Descending

$totalBytes = [int64](($rows | Measure-Object Bytes -Sum).Sum)
$backend = @($rows | Where-Object { $_.Kind -eq 'backend' })
$backendBytes = [int64](($backend | Measure-Object Bytes -Sum).Sum)
$count = @($rows).Count

$version = 'unknown'
$main = $rows | Where-Object { $_.Path -and $_.Kind -eq 'app' } | Select-Object -First 1
if ($main) {
  $verFile = Join-Path (Split-Path $main.Path) 'version'
  if (Test-Path $verFile) { $version = (Get-Content $verFile -Raw).Trim() }
}

$result = [ordered]@{
  timestamp             = (Get-Date).ToString('o')
  host                  = $env:COMPUTERNAME
  os                    = 'windows'
  os_version            = [System.Environment]::OSVersion.Version.ToString()
  electron              = $version
  process_count         = $count
  total_rss_bytes       = $totalBytes
  total_rss_mib         = [math]::Round($totalBytes / 1MB, 1)
  backend_process_count = $backend.Count
  backend_rss_bytes     = $backendBytes
  backend_rss_mib       = [math]::Round($backendBytes / 1MB, 1)
}

if ($Json) {
  [pscustomobject]$result | ConvertTo-Json -Compress
} else {
  "Surf baseline  $($result.timestamp)  host=$($result.host)  windows=$($result.os_version)  electron=$version"
  "{0,-26} {1,14} {2,10}" -f 'metric', 'value', 'MiB'
  "{0,-26} {1,14} {2,10}" -f ('-' * 26), ('-' * 14), ('-' * 10)
  "{0,-26} {1,14} {2,10}" -f 'process count', $count, ''
  "{0,-26} {1,14} {2,10}" -f 'total RSS (bytes)', $totalBytes, $result.total_rss_mib
  "{0,-26} {1,14} {2,10}" -f 'surf-backend processes', $backend.Count, ''
  "{0,-26} {1,14} {2,10}" -f 'surf-backend RSS (bytes)', $backendBytes, $result.backend_rss_mib
  if ($count -eq 0) { "No Surf processes found. Start Surf, let it settle, then run again." }
}

if ($List -and $count -gt 0) {
  ""
  $rows | Format-Table PID, RSS_MiB, Kind, Name -AutoSize
}
