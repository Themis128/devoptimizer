# VHDX Compaction with Proper Unlock Chain
# Follows the documented procedure from AGENTS.md

$ErrorActionPreference = 'Continue'
$logFile = 'D:/DevOptimizer/logs/nightly-wsl-vhdx-compact.log'

function Log($message) {
    $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    "$timestamp $message" | Tee-Object -FilePath $logFile -Append
}

Log "=== VHDX Compaction Run (Manual) ==="

# Step 0: Check if already ran today (once/day stamp)
$ranStamp = 'D:/DevOptimizer/logs/.nightly-compact-fired'
if (Test-Path $ranStamp) {
    $stamp = Get-Content $ranStamp -ErrorAction SilentlyContinue
    if ($stamp -eq (Get-Date -Format 'yyyy-MM-dd')) {
        Log "Already ran today - exiting"
        exit 0
    }
}
Set-Content -Path $ranStamp -Value (Get-Date -Format 'yyyy-MM-dd')

# Step 1: Stop Docker Desktop service
Log "Stopping Docker Desktop service..."
try {
    Stop-Service -Name 'com.docker.service' -Force -ErrorAction Stop
    Log "Docker service stopped"
} catch {
    Log "Docker service stop (may already be stopped): $_"
}

# Step 2: Try graceful docker-desktop shutdown
Log "Issuing docker-desktop shutdown..."
try {
    wsl.exe -d docker-desktop -- shutdown 2>$null
    Log "docker-desktop shutdown issued"
} catch {
    Log "docker-desktop shutdown (non-fatal): $_"
}

# Step 3: Full WSL shutdown
Log "Running wsl --shutdown..."
wsl.exe --shutdown 2>&1 | Out-Null
Log "wsl --shutdown completed"

Start-Sleep -Seconds 5

# Step 4: Find VHDX targets
$targets = @()
Get-ChildItem "$env:LOCALAPPDATA\wsl" -Recurse -Filter *.vhdx -Force -ErrorAction SilentlyContinue | ForEach-Object { $targets += $_.FullName }
Get-ChildItem 'C:\WSL' -Recurse -Filter *.vhdx -Force -ErrorAction SilentlyContinue | ForEach-Object { $targets += $_.FullName }
$dockerDisk = "$env:LOCALAPPDATA\Docker\wsl\disk\docker_data.vhdx"
if (Test-Path $dockerDisk) { $targets += $dockerDisk }
$targets = $targets | Select-Object -Unique

Log "Found $($targets.Count) VHDX file(s) to compact"

# Step 5: Try to compact each VHDX
foreach ($v in $targets) {
    $name = Split-Path $v -Leaf
    $sizeBefore = [math]::Round((Get-Item $v).Length/1GB, 2)
    Log "$name: $sizeBefore GB before compact"
    
    # Test if unlocked
    function Test-Unlocked($p) {
        try { 
            $fs = [IO.File]::Open($p, 'Open', 'Read', 'None')
            $fs.Close()
            return $true 
        } catch { 
            return $false 
        }
    }
    
    if (-not (Test-Unlocked $v)) {
        Log "$name: still locked after wsl shutdown"
        
        # Try the unlock chain
        Log "$name: attempting unlock chain..."
        
        # Kill any remaining vmmem processes
        Get-Process -Name 'vmmemWSL', 'vmwp', 'vmmem' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue | Out-Null
        
        Start-Sleep 5
        
        # Restart WSL services
        Log "Restarting vmcompute and WslService..."
        $vmWorkers = @(Get-Process -Name 'vmmemWSL','vmwp','vmmem' -ErrorAction SilentlyContinue)
        
        if ($vmWorkers.Count -eq 0) {
            # Safe to restart services
            if ((Get-Service 'vmcompute' -ErrorAction SilentlyContinue).Status -eq 'Running') {
                $j = Start-Job -ScriptBlock { Restart-Service -Name 'vmcompute' -Force }
                Wait-Job $j -Timeout 45 | Out-Null
                Remove-Job $j -Force -ErrorAction SilentlyContinue
            }
            if ((Get-Service 'WslService' -ErrorAction SilentlyContinue).Status -eq 'Running') {
                $j = Start-Job -ScriptBlock { Restart-Service -Name 'WslService' -Force }
                Wait-Job $j -Timeout 45 | Out-Null
                Remove-Job $j -Force -ErrorAction SilentlyContinue
            }
            Start-Sleep 10
        } else {
            Log "VM workers still alive - skipping service restart (host reboot may be needed)"
            try {
                . 'D:/DevOptimizer/scripts/lib/Notify.ps1'
                Send-DevOptAlert -Severity Critical -Force -Title 'WSL VM worker unkillable' -Message "VHDX $name still locked; VM workers survived. Host reboot required." -Tags 'wsl','vhdx'
            } catch {}
        }
    }
    
    if (Test-Unlocked $v)) {
        Log "$name: unlocked - attempting Optimize-VHD"
        try {
            Optimize-VHD -Path $v -Mode Full -ErrorAction Stop
            $sizeAfter = [math]::Round((Get-Item $v).Length/1GB, 2)
            Log "$name: $sizeBefore GB -> $sizeAfter GB (reclaimed $([math]::Round($sizeBefore-$sizeAfter, 2)) GB)"
        } catch {
            Log "$name: Optimize-VHD failed - $_"
            
            # Try diskpart as fallback for sparse disks
            if ((& fsutil sparse queryflag $v 2>&1) -match 'set as sparse') {
                Log "$name: trying diskpart fallback for sparse disk"
                $dpScript = Join-Path $env:TEMP "vhdx-compact-$([guid]::NewGuid().ToString('N')).txt"
                @(
                    "select vdisk file=`"$v`"",
                    'attach vdisk readonly',
                    'compact vdisk',
                    'detach vdisk'
                ) | Set-Content -Path $dpScript -Encoding ascii
                $dpOut = & diskpart.exe /s $dpScript 2>&1
                Remove-Item $dpScript -Force -ErrorAction SilentlyContinue
                $dpText = $dpOut | Out-String
                if ($dpText -match 'successfully compacted|percent completed:\s*100') {
                    $sizeAfter = [math]::Round((Get-Item $v).Length/1GB, 2)
                    Log "$name: diskpart compact ok - $sizeAfter GB (was $sizeBefore GB)"
                } else {
                    Log "$name: diskpart inconclusive - $(($dpText -split "`n" | Select-Object -Last 3) -join ' | ')"
                }
            }
        }
    } else {
        Log "$name: still locked after unlock chain - SKIP"
    }
}

# Step 6: Restart Docker Desktop
Log "Restarting Docker Desktop..."
Start-Service -Name 'com.docker.service' -Force -ErrorAction SilentlyContinue
$dockerExe = "$env:LOCALAPPDATA\Programs\DockerDesktop\Docker Desktop.exe"
if (Test-Path $dockerExe) {
    Start-Process $dockerExe
    Log "Docker Desktop started"
}

Log "=== VHDX Compaction Complete ==="