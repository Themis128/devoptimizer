[CmdletBinding()]
param(
  [string]$WatchdogScript = 'D:\DevOptimizer\scripts\check-wsl-memory-pressure.ps1'
)
$ErrorActionPreference = 'Stop'
$text = Get-Content -LiteralPath $WatchdogScript -Raw
$laneIdx = $text.IndexOf('Elevated-once lane')
$sshdIdx = $text.IndexOf('sshd ensure')
$rewrapIdx = $text.IndexOf('rewrap-headless')
$logInitIdx = $text.IndexOf('wsl-memory-pressure.log')
[pscustomobject]@{
  script = $WatchdogScript
  laneMarkerIndex = $laneIdx
  sshdMaintenanceIndex = $sshdIdx
  rewrapMaintenanceIndex = $rewrapIdx
  laneFirst = ($laneIdx -ge 0 -and $sshdIdx -ge 0 -and $laneIdx -lt $sshdIdx)
  logFileInitializedBeforeLane = ($logInitIdx -ge 0 -and $laneIdx -ge 0 -and $logInitIdx -lt $laneIdx)
  recommendation = if ($laneIdx -lt 0) {
    'missing elevated-once lane marker'
  } elseif ($sshdIdx -ge 0 -and $laneIdx -gt $sshdIdx) {
    'move elevated-once lane before unrelated maintenance so one-shot admin work is not blocked'
  } elseif (-not ($logInitIdx -ge 0 -and $logInitIdx -lt $laneIdx)) {
    'initialize logFile before the lane block so lane bookkeeping/removal cannot fail'
  } else {
    'layout OK'
  }
} | ConvertTo-Json
