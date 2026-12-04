<#
.SYNOPSIS
    WSL2/Docker-Desktop integration watchdog - detects and repairs the failure
    modes that trigger Docker Desktop's "WSL integration unexpectedly stopped"
    popup, so the popup never needs answering.
.DESCRIPTION
    Runs every 30 min via the DevOptimizer-WSL-Repair scheduled task. Checks,
    in order, and only acts when something is actually broken (idempotent):

      1. Ubuntu-24.04 distro is reachable (wsl -d starts it on demand)
      2. ~/.docker/run is creatable as the login user and no top-level ~ entry
         is root-owned
         (root-owned home was the 2026-11-10 incident: Docker's
         'mkdir -p ~/.docker/run' failed -> integration stopped -> popup)
         -> repairs with 'wsl -u root chown -R <user>:<user> ~'
      3. /var/run/docker.sock exists in Ubuntu-24.04 and the docker CLI can
         reach the engine -> if missing while Docker Desktop is running,
         restarts Docker Desktop (quit + relaunch) and re-verifies, but only
         when the engine is also unreachable from Windows (docker.exe info).
         A WSL-only failure (engine up from Windows) is logged as degraded.

    All commands run as direct argv (no bash -c) to avoid PS->wsl quoting
    issues. All actions logged to logs\wsl-repair.log. -DryRun reports only.
    Never touches docker-desktop distro data or containers beyond the
    Docker Desktop restart (containers have their own restart policies).
#>
#requires -Version 5.1
# CATEGORY: maintenance

[CmdletBinding()]
param(
    [string]$Distro = 'Ubuntu-24.04',
    [string]$Root   = 'D:\DevOptimizer',
    [switch]$DryRun
)

$ErrorActionPreference = 'Continue'
$logFile = Join-Path $Root 'logs\wsl-repair.log'

function Log([string]$msg) {
    $line = '{0} {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $msg
    try {
        # rotate at ~1 MB: keep the tail so the 1-min schedule can't grow it forever
        if ((Test-Path $logFile) -and (Get-Item $logFile).Length -gt 1MB) {
            $tail = Get-Content $logFile -Tail 2000 -ErrorAction SilentlyContinue
            Set-Content -Path $logFile -Value $tail -Encoding UTF8
        }
        Add-Content -Path $logFile -Value $line -ErrorAction Stop
    } catch { }
    Write-Host $line
}

function WslArgs {
    # Direct argv into the distro - no shell, no quoting pitfalls.
    # Usage: WslArgs @('mkdir','-p','/home/x/.docker/run')  [as root: -Root]
    param([string[]]$A, [switch]$Root)
    $exeArgs = @('-d', $Distro)
    if ($Root) { $exeArgs += @('-u', 'root') }
    $exeArgs += '--'
    $exeArgs += $A
    # CREATE_NO_WINDOW spawn - bare '& wsl.exe' allocates a visible console
    # (popup flash) even when this script runs under conhost --headless.
    $psi = [System.Diagnostics.ProcessStartInfo]::new('wsl.exe')
    foreach ($a in $exeArgs) { [void]$psi.ArgumentList.Add($a) }
    $psi.CreateNoWindow = $true; $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
    $proc = [System.Diagnostics.Process]::Start($psi)
    $outTxt = $proc.StandardOutput.ReadToEnd() + $proc.StandardError.ReadToEnd()
    if (-not $proc.WaitForExit(60000)) { try { $proc.Kill() } catch {}; return @{ Code = -1; Out = $outTxt.Trim() } }
    return @{ Code = $proc.ExitCode; Out = $outTxt.Trim() }
}

function DockerExeProbe {
    # Engine probe from the Windows side via Docker Desktop's own docker.exe
    # (PATH-independent, no wsl.exe hop). Fails closed: Ok only on exit 0 + x.y.
    # 2026-12-04: the WSL probe timed out twice under VM memory pressure while
    # the engine was healthy, and the restart bounce crash-recovered
    # social-postgres twice. Both DD kill paths ask this first.
    $exe = Join-Path $env:LOCALAPPDATA 'Programs\DockerDesktop\resources\bin\docker.exe'
    if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) { return @{ Ok = $false; Out = 'docker.exe not found' } }
    $psi = [System.Diagnostics.ProcessStartInfo]::new($exe)
    [void]$psi.ArgumentList.Add('info')
    [void]$psi.ArgumentList.Add('--format')
    [void]$psi.ArgumentList.Add('{{.ServerVersion}}')
    $psi.CreateNoWindow = $true; $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
    try { $proc = [System.Diagnostics.Process]::Start($psi) } catch { return @{ Ok = $false; Out = "spawn failed: $($_.Exception.Message)" } }
    # Async reads: a sync ReadToEnd() only returns at EOF, so a hung docker.exe
    # would sit on it forever and never reach the 20s cap below.
    $outT = $proc.StandardOutput.ReadToEndAsync(); $errT = $proc.StandardError.ReadToEndAsync()
    if (-not $proc.WaitForExit(20000)) {
        try { $proc.Kill() } catch { }
        return @{ Ok = $false; Out = 'docker.exe info timed out after 20s' }
    }
    $outTxt = ($outT.Result + $errT.Result).Trim()
    $ok = ($proc.ExitCode -eq 0 -and $outTxt -match '^\d+\.\d+')
    return @{ Ok = $ok; Out = $outTxt }
}

Log "=== WSL repair check (dryRun=$DryRun) ==="

# --- 1. Distro reachable? ---
$probe = WslArgs @('echo', '__WSL_OK__')
if ($probe.Out -notmatch '__WSL_OK__') {
    Log "[$Distro] not installed/unreachable - skipping"
    return
}

# --- 2. Home ownership + ~/.docker/run ---
$userR = WslArgs @('whoami')
$user  = $userR.Out.Trim()
$hd      = "/home/$user"

$mkdirTest = WslArgs @('mkdir', '-p', "$hd/.docker/run")
$foreign   = WslArgs @('find', $hd, '-maxdepth', '1', '!', '-user', $user)
$foreignN  = @($foreign.Out -split "`n" | Where-Object { $_.Trim() }).Count

# A wsl.exe invocation failure (Code -1 / empty output) is a transient vsock
# flake, NOT a permissions problem - re-probe before triggering chown -R.
if ($mkdirTest.Code -ne 0 -and $mkdirTest.Out -eq '') {
    $reprobe = WslArgs @('echo', '__WSL_OK__')
    if ($reprobe.Out -notmatch '__WSL_OK__') {
        Log "[home] SKIP: wsl call failed (mkdirExit=$($mkdirTest.Code)) and distro unreachable - transient, not an ownership fault"
        $foreignN = 0
    } else {
        $mkdirTest = WslArgs @('mkdir', '-p', "$hd/.docker/run")
    }
}

if ($mkdirTest.Code -ne 0 -or $foreignN -gt 0) {
    Log ("[home] BROKEN user={0} mkdirExit={1} foreignTopLevel={2}" -f $user, $mkdirTest.Code, $foreignN)
    if (-not $DryRun) {
        Log "[home] repairing: chown -R $user`:$user $hd"
        $fix = WslArgs @('chown', '-R', "$user`:$user", $hd) -Root
        $fix2 = WslArgs @('mkdir', '-p', "$hd/.docker/run")
        $fix2b = WslArgs @('chown', "$user`:$user", "$hd/.docker", "$hd/.docker/run") -Root
        Log ("[home] repair chownExit={0} mkdirExit={1} chownDockerExit={2}" -f $fix.Code, $fix2.Code, $fix2b.Code)
    }
} else {
    Log "[home] OK ($user)"

    # --- 2b. Re-enable DD WSL integration if it was turned off ---
    # 2026-11-13: when the vsock exec channel wedges, Docker Desktop's distro-
    # proxy push fails on every retry and re-pops the "integration stopped"
    # dialog each time. To stop the retry storm the integration was disabled
    # in settings-store.json. Only safe to restore when the distro answers
    # wsl.exe (proven above) - otherwise the popups resume.
    $settingsPath = "$env:APPDATA\Docker\settings-store.json"
    try {
        $st = Get-Content $settingsPath -Raw -ErrorAction Stop | ConvertFrom-Json
        if (-not $st.PSObject.Properties['IntegratedWslDistros']) {
            # DD >= 4.98 (2026-11-14) rewrote settings-store.json to a minimal
            # schema without IntegratedWslDistros - WSL integration defaults to
            # the default distro (engine reachable with the key absent).
            # Nothing to re-enable; the [docker] engine check below is the
            # real probe. Do NOT inject the key: DD ignores unknown settings
            # keys and would rewrite the file on next start anyway.
            Log "[integration] no IntegratedWslDistros key (DD 4.98+ schema) - default-distro integration governs, skipping"
        } elseif (@($st.IntegratedWslDistros) -notcontains $Distro) {
            if (-not $DryRun) {
                $st.IntegratedWslDistros = @($st.IntegratedWslDistros | Where-Object { $_ }) + @($Distro)
                $st | ConvertTo-Json -Depth 20 | Set-Content $settingsPath -Encoding UTF8
                Log "[integration] re-enabled $Distro in settings-store.json (distro reachable; DD will re-push the proxy)"
            } else {
                Log "[integration] would re-enable $Distro (dry-run)"
            }
        }
    } catch {
        Log "[integration] settings check failed: $($_.Exception.Message)"
    }
}

# --- 3. docker.sock + engine reachability ---
$sock = WslArgs @('test', '-S', '/var/run/docker.sock')
$engineOk = $false
$winOk = $false   # engine answered from Windows (DockerExeProbe) despite the WSL failure
$engVer = ''
if ($sock.Code -eq 0) {
    $eng = WslArgs @('timeout', '8', 'docker', 'info', '--format', '{{.ServerVersion}}')
    $engineOk = ($eng.Code -eq 0 -and $eng.Out -match '^\d+\.\d+')
    $engVer = $eng.Out
}
$ddRunning = [bool](Get-Process -Name 'Docker Desktop' -ErrorAction SilentlyContinue)

if ($sock.Code -ne 0 -or -not $engineOk) {
    # Confirm once before restarting: a single 8s timeout under VM memory
    # pressure (vmmemWSL at cap) is transient - restarting DD on it bounces
    # 50+ containers and re-triggers the cli-tools mount race.
    if ($sock.Code -eq 0) {
        Start-Sleep -Seconds 15
        $eng = WslArgs @('timeout', '15', 'docker', 'info', '--format', '{{.ServerVersion}}')
        if ($eng.Code -eq 0 -and $eng.Out -match '^\d+\.\d+') {
            $engineOk = $true
            $engVer = $eng.Out
            Log "[docker] first probe failed, second probe OK (ver=$engVer) - transient, no restart"
        }
    }
}
if ($sock.Code -ne 0 -or -not $engineOk) {
    # 2026-12-04: last word before a DD restart belongs to the engine itself,
    # probed from Windows. If it answers, only the WSL integration path is
    # degraded - log it and fall through to 3a/3b, never restart on it.
    $winProbe = DockerExeProbe
    if ($winProbe.Ok) {
        $winOk = $true
        $engVer = $winProbe.Out
        Log "[docker] WSL probe failed but engine reachable from Windows (ver=$engVer) - integration path degraded, NOT restarting Docker Desktop"
    }
}
if (($sock.Code -ne 0 -or -not $engineOk) -and -not $winOk) {
    Log ("[docker] BROKEN sock={0} engine={1}({2}) dockerDesktopRunning={3} win={4}" -f ($sock.Code -eq 0), $engineOk, $engVer, $ddRunning, ($winProbe.Out -replace '\s+', ' '))
    if (-not $DryRun) {
        if ($ddRunning) {
            Log '[docker] restarting Docker Desktop'
            Get-Process -Name 'Docker Desktop' -ErrorAction SilentlyContinue | Stop-Process -Force
            Start-Sleep -Seconds 5
            Start-Process "$env:LOCALAPPDATA\Programs\DockerDesktop\Docker Desktop.exe"
            $deadline = (Get-Date).AddMinutes(3)
            do {
                Start-Sleep -Seconds 10
                $eng = WslArgs @('timeout', '8', 'docker', 'info', '--format', '{{.ServerVersion}}')
            } while (-not ($eng.Code -eq 0 -and $eng.Out -match '^\d+\.\d+') -and (Get-Date) -lt $deadline)
            Log ("[docker] post-restart engineOk={0} ver={1}" -f ($eng.Code -eq 0 -and $eng.Out -match '^\d+\.\d+'), $eng.Out)

            # --- 3a-i. Engine still dead after DD restart: scripted
            # docker/for-win#13426 integration reset. Replaces the manual
            # "clear integratedWslDistros -> restart -> re-enable via Apply &
            # restart" GUI dance - settings-store.json edits while DD is
            # stopped are picked up on next start (verified 2026-11-13).
            # Gate: only when the wsl exec channel itself answers - if it is
            # wedged the fix is wsl --shutdown (exit-gate heal), not this.
            # Once/day stamp: repeated DD stop/start churns every container.
            if (-not ($eng.Code -eq 0 -and $eng.Out -match '^\d+\.\d+')) {
                # 2026-12-04: engine answering from Windows right after the
                # restart means the WSL path is merely not republished yet - the
                # #13426 reset would stop/start DD a second time for nothing.
                $winProbe = DockerExeProbe
                if ($winProbe.Ok) {
                    Log "[docker] engine up from Windows (ver=$($winProbe.Out)) after restart - WSL path not republished yet, skipping integration reset"
                } else {
                    $chan = WslArgs @('echo', '__WSL_OK__')
                    if (-not $settingsPath) { $settingsPath = "$env:APPDATA\Docker\settings-store.json" }
                    $rstStamp = Join-Path $Root 'logs\.dd-integration-reset'
                    $rstToday = (Test-Path $rstStamp) -and ((Get-Content $rstStamp -Raw).Trim() -eq (Get-Date -Format 'yyyy-MM-dd'))
                    if (-not $rstToday) {
                        if ($chan.Out -match '__WSL_OK__') {
                            Log '[docker] engine dead after DD restart - running scripted #13426 integration reset'
                            Get-Process -Name 'Docker Desktop' -ErrorAction SilentlyContinue | Stop-Process -Force
                            Start-Sleep -Seconds 5
                            try {
                                $st = Get-Content $settingsPath -Raw -ErrorAction Stop | ConvertFrom-Json
                                # 2026-11-25: write the final state directly — the key with ONLY the
                                # target distro. Never write @(): PS5.1 serializes empty arrays as null,
                                # and DD panics on startup parsing it. Single-element arrays serialize
                                # correctly as ["distro"] (verified). Key ABSENCE is also dangerous:
                                # DD regenerates it as null on shutdown (observed 2026-11-25).
                                if (-not $st.PSObject.Properties['IntegratedWslDistros']) {
                                    $st | Add-Member -MemberType NoteProperty -Name IntegratedWslDistros -Value @($Distro)
                                } else {
                                    $st.IntegratedWslDistros = @($Distro)
                                }
                                $st | ConvertTo-Json -Depth 20 | Set-Content $settingsPath -Encoding UTF8
                                # DD 4.98+ schema: key absent - the DD restart below
                                # IS the reset (integration rides the default-distro
                                # default; verified 2026-11-14 engine reachable with
                                # the key gone).
                            } catch { Log "[integration] settings reset failed: $($_.Exception.Message)" }
                            Start-Process "$env:LOCALAPPDATA\Programs\DockerDesktop\Docker Desktop.exe"
                            $deadline = (Get-Date).AddMinutes(4)
                            do {
                                Start-Sleep -Seconds 10
                                $eng = WslArgs @('timeout', '8', 'docker', 'info', '--format', '{{.ServerVersion}}')
                            } while (-not ($eng.Code -eq 0 -and $eng.Out -match '^\d+\.\d+') -and (Get-Date) -lt $deadline)
                            Log ("[docker] post-reset engineOk={0} ver={1}" -f ($eng.Code -eq 0 -and $eng.Out -match '^\d+\.\d+'), $eng.Out)
                            if ($eng.Code -eq 0 -and $eng.Out -match '^\d+\.\d+') {
                                try {
                                    $st = Get-Content $settingsPath -Raw -ErrorAction Stop | ConvertFrom-Json
                                    if ($st.PSObject.Properties['IntegratedWslDistros'] -and
                                        @($st.IntegratedWslDistros) -notcontains $Distro) {
                                        $st.IntegratedWslDistros = @($st.IntegratedWslDistros | Where-Object { $_ }) + @($Distro)
                                        $st | ConvertTo-Json -Depth 20 | Set-Content $settingsPath -Encoding UTF8
                                        Log "[integration] re-added $Distro post-reset (DD re-pushes proxy)"
                                    }
                                } catch { Log "[integration] re-add failed: $($_.Exception.Message)" }
                            }
                            Set-Content -Path $rstStamp -Value (Get-Date -Format 'yyyy-MM-dd')
                        } else {
                            Log '[docker] integration reset skipped - wsl exec channel dead (vsock wedge class; exit-gate heal owns it)'
                        }
                    }
                }
            }
        } else {
            Log '[docker] Docker Desktop not running - leaving stopped (socket absence is expected)'
        }
    }
} else {
    if ($winOk) {
        Log "[docker] DEGRADED (engine $engVer reachable from Windows, WSL path down)"
    } else {
        Log "[docker] OK (engine $engVer reachable)"
    }

    # --- 3a. dd-user-distro-proxy (fs bridge for \\wsl.localhost bind-mounts) ---
    # When the distro proxy exits, docker.sock + shared-sockets can still be
    # re-published by Docker Desktop, but hashed bind-mounts under
    # /mnt/wsl/docker-desktop-bind-mounts/<distro>/<hash> go dead: fresh mounts
    # of \\wsl.localhost\<distro>\... sources materialize as EMPTY DIRECTORIES
    # inside containers (incident 2026-11-13: promtail config + cloudflared
    # entrypoint crash-loops). The proxy cannot be reliably respawned while the
    # vsock plane is wedged - only a full wsl --shutdown heals it (nightly
    # compaction / Devin-exit gate). Detection here is log-only: containers
    # created while the bridge is dead need force-recreate after the heal.
    $proxyAlive = WslArgs @('pgrep', '-f', 'user-distro-proxy')
    if ($proxyAlive.Code -eq 0) {
        Log '[fsbridge] distro proxy alive'
    } else {
        $deadMounts = WslArgs @('bash', '-lc', 'find /mnt/wsl/docker-desktop-bind-mounts -maxdepth 3 -type d -empty 2>/dev/null | wc -l')
        Log ("[fsbridge] DISTRO PROXY DEAD - UNC-sourced bind-mounts will be empty dirs (empty mount dirs: {0}). Heals on wsl --shutdown + DD restart; affected containers need force-recreate after." -f $deadMounts.Out.Trim())
    }

    # --- 3b. stack-watchers docker-cli bind-mount (cli-tools iso race) ---
    # The compose stack bind-mounts /mnt/wsl/docker-desktop/cli-tools/usr/bin/docker
    # into stack-watchers. After every docker-desktop distro restart the VM-side
    # path is an empty dir until Ubuntu re-mounts the docker-wsl-cli iso - if the
    # container is (re)created in that window the mount materializes as an empty
    # dir and heal_supervisor dies on "exec: is a directory: permission denied"
    # (incidents 2026-11-13 x2 incl. after DD 4.99.0 update). Detection: exec a
    # `test -f` - empty dir is not a regular file. Repair: recreate once the
    # Ubuntu-side iso is back; otherwise log and let the next pass retry.
    $swName = 'stack-watchers'
    $swRunning = WslArgs @('docker','inspect','-f','{{.State.Running}}',$swName)
    # 2026-12-04: cli-mount repair skipped while the WSL engine path is degraded - a failed docker exec must not trigger a needless recreate.
    if ($swRunning.Out.Trim() -eq 'true' -and $engineOk) {
        $mountOk = WslArgs @('docker','exec',$swName,'test','-f','/usr/bin/docker')
        if ($mountOk.Code -ne 0) {
            $iso = WslArgs @('grep','-qs','cli-tools.*iso9660','/proc/mounts')
            if ($iso.Code -eq 0) {
                Log "[$swName] docker-cli mount is an empty dir - recreating (iso remounted)"
                if (-not $DryRun) {
                    $proj = '/home/' + $user + '/cu130-slim'
                    [void](WslArgs @('bash','-lc',"echo `"\$(date -u +%FT%TZ) devoptimizer-wsl-repair refix $swName mount`" > $proj/.deploy.lock"))
                    $rec = WslArgs @('bash','-lc',"cd $proj && docker compose up -d --force-recreate $swName 2>&1 | tail -3; rm -f $proj/.deploy.lock")
                    $recOut = ($rec.Out -split "`n" | Select-Object -Last 3) -join ' | '
                    $mountOk2 = WslArgs @('docker','exec',$swName,'test','-f','/usr/bin/docker')
                    Log ("[$swName] recreate exit={0} mountOk={1} out={2}" -f $rec.Code, ($mountOk2.Code -eq 0), $recOut)
                }
            } else {
                Log "[$swName] docker-cli mount broken but cli-tools iso not remounted yet - will retry next pass"
            }
        }
    }
}

# --- 4. Weekly WSL self-update (stamp-gated) ---
# Many vsock-timeout / wsl-bootstrap failures are fixed upstream
# (docker/for-win#14841, microsoft/WSL#42006). wsl --update is safe with
# distros running - the new kernel activates on next VM start.
$updStamp = Join-Path $Root 'logs\.wsl-update-stamp'
$updDue = (-not (Test-Path $updStamp)) -or ((Get-Item $updStamp).LastWriteTime -lt (Get-Date).AddDays(-7))
if ($updDue) {
    if (-not $DryRun) {
        Log '[wsl] weekly update check: wsl --update --web-download'
        $upd = (& wsl.exe --update --web-download 2>&1 | Out-String).Trim() -replace '\s+', ' '
        if ($upd.Length -gt 200) { $upd = $upd.Substring(0, 200) }
        Log ("[wsl] update exit={0} out={1}" -f $LASTEXITCODE, $upd)
        Set-Content -Path $updStamp -Value (Get-Date -Format o) -ErrorAction SilentlyContinue
    } else {
        Log '[wsl] weekly update check due (dry-run, skipped)'
    }
}

Log '=== WSL repair check done ==='
