[CmdletBinding()]
param(
  [string[]]$MountPoint,
  [switch]$IncludeArtifactCheck
)

$ErrorActionPreference = 'Continue'

function Get-SafeKeyProtectorSummary($Volume) {
  foreach ($kp in @($Volume.KeyProtector)) {
    [pscustomobject]@{
      MountPoint       = $Volume.MountPoint
      KeyProtectorType = $kp.KeyProtectorType
      KeyProtectorId   = $kp.KeyProtectorId
      # Never emit RecoveryPassword or any key material here.
    }
  }
}

$bitlockerAccessDenied = $false
try {
  $volumes = if ($MountPoint) {
    foreach ($mp in $MountPoint) { Get-BitLockerVolume -MountPoint $mp -ErrorAction Stop }
  } else {
    Get-BitLockerVolume -ErrorAction Stop
  }
} catch {
  $bitlockerAccessDenied = $true
  $volumes = @()
  Write-Output 'BITLOCKER_POSTURE_REQUIRES_ELEVATION: BitLocker volume WMI/CIM data is not readable from this non-elevated shell. Run through the DevOptimizer elevated-once lane or another approved elevated path.'
}

Write-Output '=== BitLocker volume posture (key material intentionally omitted) ==='
foreach ($v in @($volumes)) {
  [pscustomobject]@{
    MountPoint          = $v.MountPoint
    VolumeType          = $v.VolumeType
    ProtectionStatus    = $v.ProtectionStatus
    VolumeStatus        = $v.VolumeStatus
    EncryptionMethod    = $v.EncryptionMethod
    EncryptionPercentage= $v.EncryptionPercentage
    AutoUnlockEnabled   = $v.AutoUnlockEnabled
    MetadataVersion     = $v.MetadataVersion
  } | Format-List
  Get-SafeKeyProtectorSummary $v | Format-Table -AutoSize

  $types = @($v.KeyProtector | ForEach-Object { $_.KeyProtectorType })
  if ($types -notcontains 'RecoveryPassword') {
    Write-Warning "$($v.MountPoint) has no RecoveryPassword protector. Do not rotate/remove anything until a replacement recovery protector is added and backed up."
  }
  if ("$($v.ProtectionStatus)" -ne 'On' -and $v.ProtectionStatus -ne 1) {
    Write-Warning "$($v.MountPoint) protection status is $($v.ProtectionStatus), not On."
  }
}

if ($IncludeArtifactCheck) {
  Write-Output '=== Possible plaintext recovery-key artifact filenames ==='
  $roots = @(
    [Environment]::GetFolderPath('Desktop'),
    [Environment]::GetFolderPath('MyDocuments'),
    (Join-Path $env:USERPROFILE 'Downloads'),
    (Join-Path $env:USERPROFILE 'OneDrive')
  ) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -Unique

  foreach ($root in $roots) {
    Get-ChildItem -LiteralPath $root -Recurse -Force -File -ErrorAction SilentlyContinue |
      Where-Object {
        $_.Name -match '(?i)(bitlocker|recovery.?key)' -and $_.Extension -in '.txt','.pdf','.png','.jpg','.jpeg'
      } |
      Select-Object FullName, Length, CreationTime, LastWriteTime
  }
}
