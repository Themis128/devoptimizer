# check-quiesce-orphans.ps1 - detect orphaned VHDX-compaction quiesce state
# and route re-enable through the elevated-once lane.
#
# Background: Nightly-Vhdx-Compact disables probe tasks into
# logs\.quiesced-probe-tasks and re-enables them in `finally`. If the
# compactor dies mid-run (the 2026-11-26 vmcompute wedge, the 2026-12-07
# orphan), the file survives and ~25 watchdogs stay Disabled forever.
# This guard runs unelevated every 30 min: if the quiesce file is stale
# (>3h, older than any legit compaction window) and the compact task is
# NOT running, it drops a lane script that re-enables the listed tasks
# with elevation, then alerts once/day via ntfy.
#
# Register: schtasks DevOptimizer-QuiesceGuard (every 30 min, headless).

$ErrorActionPreference = 'Continue'
$qfile   = 'D:\DevOptimizer\logs\.quiesced-probe-tasks'
$laneDir = 'D:\DevOptimizer\elevated-once'
$stamp   = 'D:\DevOptimizer\logs\.quiesce-guard-notified'
$log     = 'D:\DevOptimizer\logs\quiesce-guard.log'

function W($m) { "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') $m" | Out-File $log -Append -Encoding ascii }

if (-not (Test-Path $qfile)) { exit 0 }

# Compaction legitimately quiesces for up to its 2h ExecutionTimeLimit.
# Only treat the file as orphaned when it is clearly stale.
$age = (Get-Date) - (Get-Item $qfile).LastWriteTime
if ($age.TotalHours -lt 3) { exit 0 }

$compact = Get-ScheduledTask -TaskName 'Nightly-Vhdx-Compact' -ErrorAction SilentlyContinue
if ($compact -and $compact.State -eq 'Running') { exit 0 }

# Count listed tasks still Disabled - if none, the file is stale residue.
$stillDisabled = 0; $total = 0
Get-Content $qfile | ForEach-Object {
    $l = $_.Trim(); if (-not $l) { return }
    $sep = $l.LastIndexOf('|'); $p = $l.Substring(0,$sep); $n = $l.Substring($sep+1)
    $total++
    try {
        $t = Get-ScheduledTask -TaskName $n -TaskPath $p -ErrorAction Stop
        if ($t.State -eq 'Disabled') { $stillDisabled++ }
    } catch { $stillDisabled++ }  # unreadable => treat as needing repair
}
if ($total -eq 0) { Remove-Item $qfile -Force -ErrorAction SilentlyContinue; W 'guard: empty quiesce file removed'; exit 0 }
if ($stillDisabled -eq 0) {
    Remove-Item $qfile -Force -ErrorAction SilentlyContinue
    W 'guard: all tasks already enabled - stale quiesce file removed'
    exit 0
}

# Orphaned quiesce confirmed -> drop lane script for elevated re-enable.
$lane = Join-Path $laneDir ('auto-reenable-quiesced-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.ps1')
@'
$ErrorActionPreference = 'Continue'
& 'D:\DevOptimizer\scripts\reenable-quiesced.ps1'
'@ | Out-File $lane -Encoding ascii
W "guard: quiesce orphan detected ($stillDisabled/$total still Disabled, file age $([int]$age.TotalHours)h) - lane dropped: $(Split-Path $lane -Leaf)"

# Alert once per day (stamp file) - ntfy topic used by DevOptimizer alerts.
if (-not (Test-Path $stamp) -or ((Get-Date) - (Get-Item $stamp).LastWriteTime).TotalHours -gt 20) {
    try {
        $tok = (Get-Content 'C:\Users\tbaltzakis\AppData\Roaming\devin\secrets\ntfy-phone-token' -Raw).Trim()
        Invoke-RestMethod -Method Post -Uri 'https://ntfy.cloudless.gr/devoptimizer-alerts' `
            -Headers @{ Authorization = "Bearer $tok" } `
            -Body "Quiesce orphan: $stillDisabled/$total probe tasks stuck Disabled (VHDX compact died mid-run). Auto re-enable lane dropped." -TimeoutSec 15 | Out-Null
        New-Item -ItemType File -Path $stamp -Force | Out-Null
    } catch { W "guard: ntfy alert failed: $($_.Exception.Message)" }
}
