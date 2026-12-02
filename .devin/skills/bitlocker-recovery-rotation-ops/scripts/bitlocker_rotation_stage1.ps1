[CmdletBinding()]
param(
  [string]$MountPoint = 'C:',
  [string]$ExpectedOldProtectorId,
  [string]$StatePath = 'D:\DevOptimizer\logs\bitlocker-rotation-stage1.json',
  [string]$ErrorPath = 'D:\DevOptimizer\logs\bitlocker-rotation-stage1.error.txt'
)

$ErrorActionPreference = 'Stop'
try {
  New-Item -ItemType Directory -Force -Path (Split-Path -Parent $StatePath) | Out-Null
  $beforeVolume = Get-BitLockerVolume -MountPoint $MountPoint -ErrorAction Stop
  $beforeRecovery = @($beforeVolume.KeyProtector | Where-Object { $_.KeyProtectorType -eq 'RecoveryPassword' })
  $beforeIds = @($beforeRecovery | ForEach-Object { [string]$_.KeyProtectorId })

  if ($beforeRecovery.Count -ne 1) {
    throw "Refusing staged rotation: expected exactly one existing RecoveryPassword protector on $MountPoint, found $($beforeRecovery.Count): $($beforeIds -join ',')"
  }
  if ($ExpectedOldProtectorId -and $beforeIds[0] -ne $ExpectedOldProtectorId) {
    throw "Refusing staged rotation: existing protector $($beforeIds[0]) does not match expected protector $ExpectedOldProtectorId"
  }

  # The returned object contains key material. Never write the object or its
  # RecoveryPassword property to console, transcript, event log, or disk.
  $newProtector = Add-BitLockerKeyProtector -MountPoint $MountPoint -RecoveryPasswordProtector -ErrorAction Stop
  Start-Sleep -Milliseconds 750

  $afterVolume = Get-BitLockerVolume -MountPoint $MountPoint -ErrorAction Stop
  $afterRecovery = @($afterVolume.KeyProtector | Where-Object { $_.KeyProtectorType -eq 'RecoveryPassword' })
  $afterIds = @($afterRecovery | ForEach-Object { [string]$_.KeyProtectorId })
  $newIds = @($afterIds | Where-Object { $beforeIds -notcontains $_ })
  if ($newIds.Count -ne 1) {
    throw "Could not identify exactly one newly added recovery protector on $MountPoint. after=$($afterIds -join ',')"
  }

  $result = [pscustomobject]@{
    timestamp = (Get-Date).ToString('o')
    volume = $MountPoint
    oldExposedProtectorId = $beforeIds[0]
    replacementProtectorId = $newIds[0]
    recoveryProtectorCountBefore = $beforeRecovery.Count
    recoveryProtectorCountAfter = $afterRecovery.Count
    allRecoveryProtectorIdsAfter = $afterIds
    tpmProtectorPresent = [bool](@($afterVolume.KeyProtector | Where-Object { $_.KeyProtectorType -eq 'Tpm' }).Count -ge 1)
    protectionStatus = "$($afterVolume.ProtectionStatus)"
    volumeStatus = "$($afterVolume.VolumeStatus)"
    keyMaterialWritten = $false
  }
  ($result | ConvertTo-Json -Depth 4) | Out-File -FilePath $StatePath -Encoding utf8 -Force
} catch {
  $_.Exception.Message | Out-File -FilePath $ErrorPath -Encoding utf8 -Force
  exit 1
}
