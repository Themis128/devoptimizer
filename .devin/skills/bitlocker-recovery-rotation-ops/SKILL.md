---
name: bitlocker-recovery-rotation-ops
description: Safely rotate an exposed BitLocker RecoveryPassword protector on Windows 11 without exposing key material. Use when a plaintext recovery-key artifact was created, uploaded, shared, printed, or cannot be ruled out; when adding a replacement protector; when backing up through the consumer Microsoft-account wizard; or when removing an old exposed protector only after backup verification.
---

# BitLocker Recovery Rotation Ops

Staged, evidence-preserving workflow for rotating a BitLocker numerical recovery
password protector on this Windows 11 host. Built for the 2026-12-02 incident
where a plaintext `recovery_key.pdf` briefly synced to OneDrive.

## Non-negotiable safety rules

- Never print, cat, screenshot, paste, copy, transcript, or commit the 48-digit
  recovery password.
- Key protector **IDs** are identifiers, not key material; scripts may record IDs.
- Never remove the last usable recovery protector.
- Never remove the old/exposed protector until the replacement protector is
  independently shown as backed up.
- Do not use the wizard's **Save to a file** or **Print the recovery key** rows.
  Those create plaintext artifacts. The automation contains guards that cancel
  accidental Print/Save dialogs, but a human/agent must still choose only
  **Save to your Microsoft account**.
- This host is a consumer Microsoft-account machine, not Entra/AD joined. The
  programmatic `BackupToAAD-BitLockerKeyProtector` / AD backup path is not
  available; use the supported consumer Microsoft-account wizard.
- Elevation is required for BitLocker mutation. Use the DevOptimizer
  elevated-once lane or another already-approved elevated path. Do not automate
  UAC and do not weaken task security.

## Official-source basis

- Microsoft BitLocker operations guide — add/reset recovery protectors:
  <https://learn.microsoft.com/en-us/windows/security/operating-system-security/data-protection/bitlocker/operations-guide>
- Microsoft BitLocker recovery process — recovery key IDs and backup retrieval:
  <https://learn.microsoft.com/en-us/windows/security/operating-system-security/data-protection/bitlocker/recovery-process>
- `Add-BitLockerKeyProtector -RecoveryPasswordProtector`:
  <https://learn.microsoft.com/en-us/powershell/module/bitlocker/add-bitlockerkeyprotector>
- `BackupToAAD-BitLockerKeyProtector` (Entra-only lane, not valid for this
  consumer machine):
  <https://learn.microsoft.com/en-us/powershell/module/bitlocker/backuptoaad-bitlockerkeyprotector>
- Microsoft consumer recovery-key backup guidance:
  <https://support.microsoft.com/en-us/windows/security/encryption/back-up-your-bitlocker-recovery-key>

## Tools

All paths are relative to this skill directory.

### 1. Stage 1 — add replacement, keep old protector

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/bitlocker_rotation_stage1.ps1 `
  -MountPoint C: `
  -ExpectedOldProtectorId '{OLD-ID}'
```

Behavior:

1. Requires exactly one existing `RecoveryPassword` protector.
2. Aborts if the existing protector ID does not match `-ExpectedOldProtectorId`.
3. Adds one random replacement recovery protector.
4. Writes only metadata/protector IDs to
   `D:\DevOptimizer\logs\bitlocker-rotation-stage1.json`.
5. Leaves both protectors in place so recovery remains possible while backup is
   verified.

If the script writes an error file, stop and inspect it. Do not retry blindly.

### 2. Backup the replacement through the consumer wizard

```bash
python3 scripts/bitlocker_backup_wizard_drive.py
```

or on Windows use the host's Python launcher in a hidden/headless lane.

Behavior:

1. Opens Windows Security.
2. Activates the **Back up recovery key** recommendation.
3. In the BitLocker wizard, activates only **Save to your Microsoft account**.
4. Cancels accidental Print/Save dialogs rather than confirming them.
5. Writes a JSON result to `C:\Users\tbaltzakis\devin-scripts\bitlocker-backup-wizard-result.json`.

If Microsoft sign-in or account selection appears, the script may stop with an
error state. Complete the sign-in manually in the wizard; do not enter passwords
or recovery keys into chat.

### 3. Stage 2 — verify backup, then remove only the exposed old protector

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/bitlocker_rotation_stage2.ps1 `
  -MountPoint C:
```

Behavior:

1. Reads stage1 state.
2. Requires both the old and replacement protector to exist before removal.
3. Writes a redacted `manage-bde -protectors -get` evidence file. Any 48-digit
   numerical password pattern is replaced with `[RECOVERY_KEY_REDACTED]`.
4. Refuses removal unless the replacement protector ID is associated with
   `Microsoft account backup` in the BitLocker protector evidence.
5. Removes only the old exposed protector.
6. Writes final metadata to `D:\DevOptimizer\logs\bitlocker-rotation-final.json`.

## Decision matrix

- Artifact never left the machine and backup already exists: document, no
  emergency rotation.
- Plaintext artifact briefly existed but targeted cloud purge is cryptographically
  or operationally verified and no sharing/download evidence exists: rotation is
  often optional for a personal machine; document the risk decision.
- Plaintext artifact synced to cloud, was shared/downloaded/printed, or cloud
  purge cannot be verified: rotate.
- Protector was used at preboot recovery: rotate after recovery per Microsoft
  guidance.

## Recovery posture checklist

1. `C:` protection remains `On`.
2. TPM protector remains present.
3. Exactly one `RecoveryPassword` protector remains after stage 2.
4. Remaining protector ID is the replacement ID.
5. Replacement backup evidence exists.
6. No plaintext `.txt`/`.pdf` recovery-key artifacts or print jobs remain.
7. Windows Security recovery-key recommendation is cleared or accurately
   explained.
