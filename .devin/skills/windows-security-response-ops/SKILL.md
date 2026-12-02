---
name: windows-security-response-ops
description: >-
  Respond to Windows 11 security-warning and sensitive-artifact incidents on the DevOptimizer host: targeted OneDrive artifact evidence/purge, BitLocker recovery-key posture/rotation decisions, and Defender full-scan completion with safe restoration of scan preferences. Use for accidental recovery-key TXT/PDF artifacts, OneDrive cloud-copy purge, yellow Windows Security shield warnings, FullScanOverdue, or BitLocker backup/rotation questions.
---

# Windows Security Response Ops

Official-source-backed response playbooks and host tools for the security-warning
incident class first handled on 2026-12-02: an accidental plaintext BitLocker
recovery-key PDF reached OneDrive, then the Windows Security shield stayed yellow
because a Defender full scan was overdue.

## Hard safety rules

- **Never print, cat, screenshot, paste, copy, or commit recovery-key material.**
  Key protector IDs are not secret; the 48-digit recovery password is.
- Never empty the OneDrive recycle bin. Use targeted purge for one item only.
- `permanentDelete` is irreversible. Require explicit user intent and the tool's
  `--yes` flag.
- Do not rotate BitLocker protectors merely because an export flow was opened.
  Rotate only when plaintext exposure is confirmed or cannot be ruled out.
- Do not remove the last usable key protector. Microsoft recommends retaining at
  least one recovery password protector.
- Defender scan preference changes are temporary. If `ScanOnlyIfIdleEnabled` is
  set false to finish a scan, restore it to true afterward.

## Sources used

- Microsoft Graph permanentDelete: <https://learn.microsoft.com/en-us/graph/api/driveitem-permanentdelete?view=graph-rest-1.0>
- Microsoft Graph driveItem restore (OneDrive Personal only): <https://learn.microsoft.com/en-us/graph/api/driveitem-restore?view=graph-rest-1.0>
- Microsoft BitLocker operations guide / protectors: <https://learn.microsoft.com/en-us/windows/security/operating-system-security/data-protection/bitlocker/operations-guide>
- Microsoft BitLocker recovery/rotation guidance: <https://learn.microsoft.com/en-us/windows/security/operating-system-security/data-protection/bitlocker/recovery-process>
- Microsoft consumer recovery-key backup guidance: <https://support.microsoft.com/en-us/windows/security/encryption/back-up-your-bitlocker-recovery-key>
- Microsoft Defender scheduled scan PowerShell guidance: <https://learn.microsoft.com/en-us/defender-endpoint/schedule-antivirus-scans-powershell>
- `Set-MpPreference -ScanOnlyIfIdleEnabled`: <https://learn.microsoft.com/en-us/powershell/module/defender/set-mppreference>
- Defender scan troubleshooting / full-scan duration: <https://learn.microsoft.com/en-us/defender-endpoint/troubleshoot-mdav-scan-issues>

## Tools

All paths below are relative to this skill directory.

### 1. BitLocker posture without exposing key material

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/bitlocker_posture.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/bitlocker_posture.ps1 -IncludeArtifactCheck
```

Outputs volume protection state and protector **types/IDs only**, never recovery
passwords. Reading BitLocker posture normally requires elevation; use the
approved elevated lane. `-IncludeArtifactCheck` searches common user/OneDrive locations for
filenames that look like plaintext recovery-key exports.

Rotation decision matrix:

- Key only backed up to Microsoft account/Entra/AD, never exported or shared:
  no emergency rotation; verify the backup exists.
- Plaintext artifact existed briefly but was locally overwritten/deleted and
  targeted cloud purge verified 404: usually no rotation for a personal machine
  when exposure window was minutes and no sharing/download evidence exists;
  document the decision.
- Plaintext artifact was shared, downloaded by another party, printed, synced to
  an unmanaged device, or cloud purge cannot be verified: rotate.

Manual rotation pattern (elevated; adapt volume/protector ID; do not print the
new password):

```powershell
$v = Get-BitLockerVolume -MountPoint C:
$old = $v.KeyProtector | Where-Object KeyProtectorType -eq 'RecoveryPassword' | Select-Object -First 1
$new = Add-BitLockerKeyProtector -MountPoint C: -RecoveryPasswordProtector
# Back up the NEW protector using the Microsoft-account/Entra/AD lane first.
# Only then remove the old protector:
Remove-BitLockerKeyProtector -MountPoint C: -KeyProtectorId $old.KeyProtectorId
```

Do not automate removal unless backup of the replacement is verified first.

### 2. Scan for local and OneDrive-sync evidence of one artifact filename

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/scan_onedrive_artifact_evidence.ps1 -FileName 'recovery_key.pdf'
```

Read-only. Reports:

- exact local file presence in common user/OneDrive/temp paths
- spool directory entries
- byte-pattern references inside OneDrive sync logs/settings, as path+offset only

This is evidence gathering, not proof of upload by itself. Correlate hits with
OneDrive `InlineUploadBatch` telemetry, resource IDs, timestamps, and file size.

### 3. Targeted OneDrive permanent purge through ms-365-mcp-server

Script: `scripts/purge_onedrive_item.py`

Prerequisites:

1. `@softeria/ms-365-mcp-server` installed on Windows (this host already has it).
2. Personal-account tenant mode: `MS365_MCP_TENANT_ID=consumers` (the script sets
   this default).
3. Device-code login completed by the user. Do not reuse another tenant/account.

Verify auth only:

```bash
python3 scripts/purge_onedrive_item.py --verify-login-only
```

Purge a live/restored item by exact path (irreversible):

```bash
python3 scripts/purge_onedrive_item.py \
  --path 'Micrososft recovery key/recovery_key.pdf' \
  --yes
```

Purge a known recycle-bin item ID using the OneDrive Personal restore workaround:

```bash
python3 scripts/purge_onedrive_item.py \
  --recycle-item-id 'DE4E60C2F0EB9733!s1e8fa46de1a945dfb80d336ce98b132c' \
  --yes
```

Why restore-then-purge: Microsoft Graph documents both `restore` and
`permanentDelete`, but permanent deletion cannot always act directly on a
recycle-bin item for OneDrive Personal. Restore only the exact item, immediately
permanently delete that same restored item, then verify the original path is 404.

Do not use Graph path deletion alone for sensitive artifacts: ordinary `DELETE`
moves the item to the recycle bin, which is not sufficient for plaintext key
material.

### 4. Defender full-scan completion lane

Script: `scripts/defender_scan_ops.ps1`

Status:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/defender_scan_ops.ps1 -Action status
```

Start a full scan and monitor completion:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/defender_scan_ops.ps1 -Action start-full
```

Behavior:

1. Sets `ScanOnlyIfIdleEnabled=false` so the full scan can progress while the
   machine is actively used.
2. Calls `Start-MpScan -ScanType FullScan`.
3. Launches a monitor that watches Defender Operational event IDs 1000/1001/1002.
4. Restores `ScanOnlyIfIdleEnabled=true` after completion/stop/timeout.

Manual restore if the monitor died:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/defender_scan_ops.ps1 -Action restore
```

Expected duration: Microsoft says full scans can take hours or even days depending
on data volume; use events/status, not CPU alone, to decide completion.

### 5. Elevation path on this host

The interactive WSL shell is non-admin. Use only the existing elevated-once lane:

1. Copy or write a small launcher into `D:\DevOptimizer\elevated-once\`.
2. Trigger `schtasks /run /tn "\DevOptimizer\WSL-Memory-Watchdog"`.
3. Confirm execution in `D:\DevOptimizer\logs\wsl-memory-pressure.log`.
4. Remove lane leftovers after the run.

Do not use GUI UAC automation, do not weaken task security, and do not leave
one-off elevated scripts in the lane.

## Incident checklist

1. Identify the exact warning in Windows Security; do not infer from the tray icon.
2. For recovery-key artifacts:
   - stop further export/print dialogs;
   - inventory artifact paths without opening them;
   - preserve evidence needed for scoped purge;
   - securely remove local artifact;
   - determine whether upload occurred;
   - targeted cloud purge and verify 404;
   - decide/document rotation need.
3. For Defender:
   - check service/signature/ RTP state first;
   - if `FullScanOverdue`, run the completion lane;
   - verify event 1001/1002 and preference restoration.
4. Final verification:
   - Windows Security warnings cleared or accurately explained;
   - no plaintext artifacts or print/spool residue;
   - OneDrive path/item 404;
   - scan preferences back at defaults.
