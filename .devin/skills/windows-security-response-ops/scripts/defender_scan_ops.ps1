[CmdletBinding()]
param(
  [ValidateSet('status','start-full','monitor','restore')]
  [string]$Action = 'status',
  [int]$MonitorMinutes = 360,
  [string]$LogPath = 'D:\DevOptimizer\logs\defender-scan-ops.log',
  [int64]$StartedAtTicks = 0
)

$ErrorActionPreference = 'Stop'

function Write-ScanLog([string]$Message) {
  $line = '{0} [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-ddTHH:mm:ssK'), $PID, $Message
  try {
    $dir = Split-Path -Parent $LogPath
    if ($dir) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    Add-Content -Path $LogPath -Value $line
  } catch {}
  Write-Output $line
}

function Get-DefenderScanEvents([int]$MaxEvents = 20) {
  try {
    Get-WinEvent -FilterHashtable @{
      LogName = 'Microsoft-Windows-Windows Defender/Operational'
      Id      = 1000,1001,1002
    } -MaxEvents $MaxEvents -ErrorAction Stop |
      Select-Object TimeCreated, Id, Message
  } catch {
    @()
  }
}

function Get-DefenderStatusObject {
  $mp = Get-MpComputerStatus
  $pref = Get-MpPreference
  [pscustomobject]@{
    Timestamp                     = Get-Date
    AMServiceEnabled              = $mp.AMServiceEnabled
    AntivirusEnabled              = $mp.AntivirusEnabled
    RealTimeProtectionEnabled     = $mp.RealTimeProtectionEnabled
    BehaviorMonitorEnabled        = $mp.BehaviorMonitorEnabled
    OnAccessProtectionEnabled     = $mp.OnAccessProtectionEnabled
    IoavProtectionEnabled         = $mp.IoavProtectionEnabled
    NISEnabled                    = $mp.NISEnabled
    AntispywareEnabled            = $mp.AntispywareEnabled
    AntivirusSignatureLastUpdated = $mp.AntivirusSignatureLastUpdated
    QuickScanOverdue              = $mp.QuickScanOverdue
    FullScanOverdue               = $mp.FullScanOverdue
    ScanOnlyIfIdleEnabled         = $pref.ScanOnlyIfIdleEnabled
    ScanParameters                = $pref.ScanParameters
    ScanScheduleDay               = $pref.ScanScheduleDay
    ScanScheduleTime              = $pref.ScanScheduleTime
  }
}

function Restore-IdleDefault {
  Set-MpPreference -ScanOnlyIfIdleEnabled $true
  Write-ScanLog 'restored ScanOnlyIfIdleEnabled=true'
}

switch ($Action) {
  'status' {
    Get-DefenderStatusObject | Format-List
    Write-Output "`nRecent scan lifecycle events (1000=start, 1001=finished, 1002=stopped):"
    Get-DefenderScanEvents -MaxEvents 12 | Format-List
    break
  }

  'restore' {
    Restore-IdleDefault
    Get-DefenderStatusObject | Format-List
    break
  }

  'start-full' {
    $before = Get-Date
    Write-ScanLog 'setting ScanOnlyIfIdleEnabled=false so the full scan can make progress while the machine is actively used'
    Set-MpPreference -ScanOnlyIfIdleEnabled $false
    Write-ScanLog 'starting Microsoft Defender full scan'
    Start-MpScan -ScanType FullScan

    $scriptPath = $PSCommandPath
    $monitorArgs = "-NoProfile -ExecutionPolicy Bypass -File `"$scriptPath`" -Action monitor -MonitorMinutes $MonitorMinutes -LogPath `"$LogPath`" -StartedAtTicks $($before.Ticks)"
    $headless = Join-Path $env:SystemRoot 'System32\conhost.exe'
    if (Test-Path $headless) {
      Start-Process -FilePath $headless -ArgumentList @('--headless', 'powershell.exe', $monitorArgs) -WindowStyle Hidden
    } else {
      Start-Process -FilePath 'powershell.exe' -ArgumentList $monitorArgs -WindowStyle Hidden
    }
    Write-ScanLog 'full scan start requested; monitor launched to restore ScanOnlyIfIdleEnabled after completion'
    break
  }

  'monitor' {
    $started = if ($StartedAtTicks -gt 0) { [datetime]::new($StartedAtTicks) } else { Get-Date }

    $deadline = (Get-Date).AddMinutes($MonitorMinutes)
    Write-ScanLog "monitoring Defender full scan started near $($started.ToString('o'))"
    $outcome = 'timeout'
    try {
      while ((Get-Date) -lt $deadline) {
        $events = Get-DefenderScanEvents -MaxEvents 30
        $finished = $events | Where-Object {
          ($_.Id -eq 1001 -or $_.Id -eq 1002) -and $_.TimeCreated -ge $started.AddMinutes(-2)
        } | Select-Object -First 1
        if ($finished) {
          $outcome = if ($finished.Id -eq 1001) { 'completed' } else { 'stopped' }
          Write-ScanLog "scan $outcome at $($finished.TimeCreated.ToString('o')): $($finished.Message -replace "`r?`n", ' ')"
          break
        }
        Start-Sleep -Seconds 30
      }
    } finally {
      try { Restore-IdleDefault } catch { Write-ScanLog "failed to restore ScanOnlyIfIdleEnabled: $($_.Exception.Message)" }
    }
    Write-ScanLog "monitor exiting; outcome=$outcome"
    break
  }
}
