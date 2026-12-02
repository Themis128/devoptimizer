---
name: elevated-once-lane-ops
description: Diagnose and safely recover the DevOptimizer elevated-once lane when one-shot admin scripts are not consumed because WSL-Memory-Watchdog is stale, wedged, or blocked by unrelated maintenance. Use for lane files stuck in D:\DevOptimizer\elevated-once, Task Scheduler Running-but-no-progress states, lane-first layout validation, or documented schtasks end/run recovery.
---

# Elevated-once Lane Ops

Operational playbook for the DevOptimizer elevated-once lane. The lane exists
because the interactive WSL shell is non-admin while `WSL-Memory-Watchdog`
already runs elevated. A `.ps1` dropped into `D:\DevOptimizer\elevated-once`
is executed by that task and then deleted.

## Safety rules

- Do not create new elevated scheduled tasks from an unelevated shell.
- Do not weaken task ACLs, disable the watchdog, or use GUI UAC automation.
- Only restart the specific watchdog task when it is demonstrably stale or
  wedged. Never kill Defender, Docker, WSL, BitLocker, or unrelated PowerShell
  processes as a shortcut.
- Lane scripts must be small, idempotent, and write their own result/error
  artifacts. They must not require interaction.
- Remove lane leftovers after execution.

## Official-source basis

- Task Scheduler multiple-instance policy:
  <https://learn.microsoft.com/en-us/windows/win32/taskschd/tasksettings-multipleinstances>
- `schtasks /end` stops only program instances started by the task:
  <https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/schtasks-end>
- Task settings behavior for already-running instances:
  <https://learn.microsoft.com/en-us/previous-versions/windows/it-pro/windows-server-2008-R2-and-2008/cc722178(v=ws.10)>

Important nuance: `IgnoreNew`/`Do not start a new instance` is a scheduler
trigger policy. Manual `schtasks /run` behavior can still be surprising, so the
lane must be audited by artifacts/heartbeats rather than assumed to have run.

## Failure mode addressed

On 2026-12-02 a one-shot BitLocker rotation script stayed in the lane while
`WSL-Memory-Watchdog` reported `Running` but produced no new memory heartbeat
for tens of minutes. The lane was also located near the end of
`check-wsl-memory-pressure.ps1`, behind sshd repair, rewrap, and other host
maintenance that can wedge during a full Defender scan.

The correct reliability design is **lane first**: consume small elevated-once
scripts before unrelated maintenance. This was applied to
`D:\DevOptimizer\scripts\check-wsl-memory-pressure.ps1` on 2026-12-02.

## Tools

All paths are relative to this skill directory.

### 1. Validate lane-first layout

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/check_lane_layout.ps1
```

Outputs JSON with marker positions and whether the lane precedes the sshd
maintenance block. Expected: `laneFirst=true`.

### 2. Audit lane health

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/audit_elevated_once_lane.ps1
```

Outputs JSON for:

- scheduled task status
- unconsumed lane files and ages
- watchdog log heartbeat age
- whether the lane is before unrelated maintenance
- stale reasons

Exit codes:

- `0`: healthy
- `2`: stale/degraded lane state
- `3`: audit error

### 3. Restart only when stale

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/audit_elevated_once_lane.ps1 -RestartIfStale
```

This uses only documented `schtasks /end` then `schtasks /run` for the exact
watchdog task. Manual starts can overlap despite `IgnoreNew`, so the tool
repeats `/end` up to five times until the task reaches `Ready`, then starts one
clean run. It does not taskkill arbitrary processes.

## Standard operating procedure

1. Drop exactly one small `.ps1` into `D:\DevOptimizer\elevated-once`.
2. Trigger the watchdog:

   ```cmd
   schtasks /run /tn "\DevOptimizer\WSL-Memory-Watchdog"
   ```

3. Poll for the script's own result/error artifact, not just lane deletion.
4. If the lane file remains, run `audit_elevated_once_lane.ps1`.
5. If stale and the task is `Running`, use `-RestartIfStale`; verify it reaches
   `Ready` before the clean `/run`.
6. Re-audit. If the task still reports Running with no heartbeat, investigate
   Task Scheduler/service health; do not keep killing processes blindly.
7. Confirm lane directory is empty after success.

## Lane script authoring contract

A good lane script:

- sets `$ErrorActionPreference='Stop'`;
- validates pre-state before mutation;
- writes JSON result metadata to `D:\DevOptimizer\logs`;
- writes a separate error file on failure;
- never writes secrets/key material;
- is safe if rerun after a partial failure;
- finishes quickly.

## Related skills

- `windows-security-response-ops` — incident-level artifact/Defender/BitLocker
  response.
- `bitlocker-recovery-rotation-ops` — staged recovery-protector rotation using
  this lane.
