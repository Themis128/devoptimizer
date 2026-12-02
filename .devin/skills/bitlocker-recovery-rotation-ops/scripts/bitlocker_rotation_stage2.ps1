[CmdletBinding()]
param(
  [string]$MountPoint = 'C:',
  [string]$StatePath = 'D:\DevOptimizer\logs\bitlocker-rotation-stage1.json',
  [string]$OutPath = 'D:\DevOptimizer\logs\bitlocker-rotation-final.json',
  [string]$ErrorPath = 'D:\DevOptimizer\logs\bitlocker-rotation-stage2.error.txt',
  [string]$EvidencePath = 'D:\DevOptimizer\logs\bitlocker-rotation-manage-bde-redacted.txt'
)

$ErrorActionPreference = 'Stop'
try {
  if (-not (Test-Path $StatePath)) { throw "stage1 state missing: $StatePath" }
  $state = Get-Content -LiteralPath $StatePath -Raw | ConvertFrom-Json
  $oldId = [string]$state.oldExposedProtectorId
  $newId = [string]$state.replacementProtectorId
  if (-not $oldId -or -not $newId -or $oldId -eq $newId) { throw 'invalid stage1 protector IDs' }

  $beforeVolume = Get-BitLockerVolume -MountPoint $MountPoint -ErrorAction Stop
  $beforeRecovery = @($beforeVolume.KeyProtector | Where-Object { $_.KeyProtectorType -eq 'RecoveryPassword' })
  $beforeIds = @($beforeRecovery | ForEach-Object { [string]$_.KeyProtectorId })
  if ($beforeIds -notcontains $oldId -or $beforeIds -notcontains $newId) {
    throw "unexpected pre-removal recovery protector set on ${MountPoint}: $($beforeIds -join ',')"
  }

  # Keep evidence, but redact any 48-digit numerical password before writing.
  $bde = (& manage-bde.exe -protectors -get $MountPoint 2>&1 | Out-String)
  $redacted = [regex]::Replace($bde, '\b\d{6}(-\d{6}){7}\b', '[RECOVERY_KEY_REDACTED]')
  $redacted | Out-File -FilePath $EvidencePath -Encoding utf8 -Force

  $escapedId = [regex]::Escape($newId)
  $backupConfirmed = [regex]::IsMatch(
    $bde,
    '(?is)ID:\s*' + $escapedId + '.{0,700}Microsoft account backup',
    [System.Text.RegularExpressions.RegexOptions]::IgnoreCase
  )
  if (-not $backupConfirmed) {
    throw "replacement protector $newId is not confirmed as Microsoft-account-backed-up; refusing to remove old protector $oldId"
  }

  Remove-BitLockerKeyProtector -MountPoint $MountPoint -KeyProtectorId $oldId -ErrorAction Stop
  Start-Sleep -Milliseconds 750

  $afterVolume = Get-BitLockerVolume -MountPoint $MountPoint -ErrorAction Stop
  $afterRecovery = @($afterVolume.KeyProtector | Where-Object { $_.KeyProtectorType -eq 'RecoveryPassword' })
  $afterIds = @($afterRecovery | ForEach-Object { [string]$_.KeyProtectorId })
  $result = [pscustomobject]@{
    timestamp = (Get-Date).ToString('o')
    volume = $MountPoint
    removedExposedProtectorId = $oldId
    remainingRecoveryProtectorIds = $afterIds
    replacementProtectorId = $newId
    replacementMicrosoftAccountBackupConfirmed = $backupConfirmed
    recoveryProtectorCountAfter = $afterRecovery.Count
    tpmProtectorPresent = [bool](@($afterVolume.KeyProtector | Where-Object { $_.KeyProtectorType -eq 'Tpm' }).Count -ge 1)
    protectionStatus = "$($afterVolume.ProtectionStatus)"
    volumeStatus = "$($afterVolume.VolumeStatus)"
    rotationComplete = ($afterRecovery.Count -eq 1 -and $afterIds[0] -eq $newId)
    keyMaterialWritten = $false
  }
  ($result | ConvertTo-Json -Depth 4) | Out-File -FilePath $OutPath -Encoding utf8 -Force
} catch {
  $_.Exception.Message | Out-File -FilePath $ErrorPath -Encoding utf8 -Force
  exit 1
}
