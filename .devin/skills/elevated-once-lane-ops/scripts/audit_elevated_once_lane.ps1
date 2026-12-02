[CmdletBinding()]
param(
  [string]$TaskName = '\DevOptimizer\WSL-Memory-Watchdog',
  [string]$LaneDir = 'D:\DevOptimizer\elevated-once',
  [string]$LogFile = 'D:\DevOptimizer\logs\wsl-memory-pressure.log',
  [string]$WatchdogScript = 'D:\DevOptimizer\scripts\check-wsl-memory-pressure.ps1',
  [int]$StaleMinutes = 15,
  [switch]$RestartIfStale,
  [int]$MaxEndAttempts = 5
)

$ErrorActionPreference = 'Continue'
$result = [ordered]@{
  timestamp = (Get-Date).ToString('o')
  taskName = $TaskName
  taskStatus = $null
  laneFiles = @()
  laneFileCount = 0
  logLastWriteTime = $null
  logAgeMinutes = $null
  laneBlockBeforeSshdMaintenance = $null
  logFileInitializedBeforeLane = $null
  stale = $false
  staleReasons = @()
  actions = @()
  errors = @()
}

try {
  $query = (& schtasks.exe /query /tn $TaskName /fo list 2>&1 | Out-String)
  if ($query -match '(?m)^Status:\s*(.+?)\s*$') { $result.taskStatus = $Matches[1] }
  if (-not $result.taskStatus) { $result.errors += 'task status not parsed'; $result.taskStatus = 'unknown' }
} catch { $result.errors += "schtasks query failed: $($_.Exception.Message)"; $result.taskStatus = 'query-failed' }

if (Test-Path $LaneDir) {
  $files = @(Get-ChildItem $LaneDir -Filter *.ps1 -File -ErrorAction SilentlyContinue)
  $result.laneFileCount = $files.Count
  $result.laneFiles = @($files | ForEach-Object {
    [pscustomobject]@{
      name = $_.Name
      length = $_.Length
      ageMinutes = [math]::Round(((Get-Date) - $_.LastWriteTime).TotalMinutes, 1)
    }
  })
}

if (Test-Path $LogFile) {
  $lw = (Get-Item $LogFile).LastWriteTime
  $result.logLastWriteTime = $lw.ToString('o')
  $result.logAgeMinutes = [math]::Round(((Get-Date) - $lw).TotalMinutes, 1)
}

if (Test-Path $WatchdogScript) {
  $text = Get-Content -LiteralPath $WatchdogScript -Raw -ErrorAction SilentlyContinue
  $laneIdx = $text.IndexOf('Elevated-once lane')
  $sshdIdx = $text.IndexOf('sshd ensure')
  if ($laneIdx -ge 0 -and $sshdIdx -ge 0) {
    $result.laneBlockBeforeSshdMaintenance = ($laneIdx -lt $sshdIdx)
  }
  $logInitIdx = $text.IndexOf('wsl-memory-pressure.log')
  if ($laneIdx -ge 0 -and $logInitIdx -ge 0) {
    $result.logFileInitializedBeforeLane = ($logInitIdx -lt $laneIdx)
  }
}

$reasons = New-Object System.Collections.Generic.List[string]
if ($result.laneFileCount -gt 0) { $reasons.Add('lane contains unconsumed .ps1 file(s)') }
if ($result.taskStatus -eq 'Running' -and $null -ne $result.logAgeMinutes -and $result.logAgeMinutes -gt $StaleMinutes) {
  $reasons.Add("task is Running but watchdog log heartbeat is $($result.logAgeMinutes) minutes old")
}
if ($result.laneBlockBeforeSshdMaintenance -eq $false) {
  $reasons.Add('elevated-once lane executes after unrelated maintenance and can be blocked by a wedge')
}
if ($result.logFileInitializedBeforeLane -eq $false) {
  $reasons.Add('watchdog logFile is initialized after the lane; lane bookkeeping/removal can fail')
}
$result.staleReasons = @($reasons)
$result.stale = ($reasons.Count -gt 0)

if ($RestartIfStale -and $result.stale) {
  try {
    # Manual starts can overlap despite IgnoreNew. End only this exact task,
    # repeating until Task Scheduler reports Ready; then start one clean run.
    for ($attempt = 1; $attempt -le $MaxEndAttempts -and $result.taskStatus -eq 'Running'; $attempt++) {
      $endOut = (& schtasks.exe /end /tn $TaskName 2>&1 | Out-String).Trim()
      $result.actions += "schtasks /end attempt ${attempt}: $endOut"
      Start-Sleep -Seconds 2
      $queryAfter = (& schtasks.exe /query /tn $TaskName /fo list 2>&1 | Out-String)
      if ($queryAfter -match '(?m)^Status:\s*(.+?)\s*$') {
        $result.taskStatus = $Matches[1]
        $result.actions += "status after end attempt ${attempt}: $($result.taskStatus)"
      }
    }
    if ($result.taskStatus -eq 'Ready') {
      $runOut = (& schtasks.exe /run /tn $TaskName 2>&1 | Out-String).Trim()
      $result.actions += "schtasks /run: $runOut"
    } else {
      $result.errors += "task did not reach Ready after $MaxEndAttempts end attempts; not starting another instance"
    }
  } catch {
    $result.errors += "restart failed: $($_.Exception.Message)"
  }
}

$result | ConvertTo-Json -Depth 6
if ($result.errors.Count -gt 0) { exit 3 }
if ($result.stale) { exit 2 }
exit 0
