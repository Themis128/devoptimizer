# Safe VHDX Compaction Script
# Compacts WSL ext4.vhdx with safety checks

Write-Host "=== Safe VHDX Compaction Starting ===" -ForegroundColor Cyan

# Check current free space
$cBefore = (Get-PSDrive C).Free / 1GB
Write-Host ("C: free before: {0:N2} GB" -f $cBefore)

# Find Ubuntu VHDX
$ubuntuVhdx = Get-Item 'C:\WSL\Ubuntu-24.04\ext4.vhdx' -ErrorAction SilentlyContinue

if (-not $ubuntuVhdx) {
    Write-Host "Ubuntu ext4.vhdx not found" -ForegroundColor Red
    exit 1
}

$sizeBefore = $ubuntuVhdx.Length / 1GB
Write-Host ("Ubuntu ext4.vhdx: {0:N2} GB" -f $sizeBefore)

# Stop WSL distro
Write-Host "Stopping WSL..." -ForegroundColor Yellow
wsl -t Ubuntu-24.04 2>$null
Start-Sleep -Seconds 3

# Check if vmmemWSL is still running
$vmmemRunning = Get-Process vmmemWSL -ErrorAction SilentlyContinue
if ($vmmemRunning) {
    Write-Host "Killing vmmemWSL..." -ForegroundColor Yellow
    Stop-Process -Name vmmemWSL -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 2
    
    # Check again
    $vmmemRunning = Get-Process vmmemWSL -ErrorAction SilentlyContinue
    if ($vmmemRunning) {
        Write-Host "vmmemWSL still running - host reboot may be needed" -ForegroundColor Red
        Write-Host "Skipping Optimize-VHD to avoid vmcompute wedge" -ForegroundColor Yellow
        exit 1
    }
}

# Kill vmwp
Write-Host "Killing vmwp processes..." -ForegroundColor Yellow
Get-Process vmwp -ErrorAction SilentlyContinue | Stop-Process -Force 2>$null
Start-Sleep -2

# Check vmcompute status before restart
$vmcomputeStatus = (Get-Service vmcompute).Status
Write-Host "vmcompute status: $vmcomputeStatus" -ForegroundColor Gray

# Restart vmcompute service
Write-Host "Restarting vmcompute service..." -ForegroundColor Yellow
Restart-Service vmcompute -Force -ErrorAction Stop
Start-Sleep -Seconds 5

# Verify vmcompute is running
$vmcomputeRunning = (Get-Service vmcompute).Status -eq 'Running'
if (-not $vmcomputeRunning) {
    Write-Host "vmcompute failed to start - host reboot needed" -ForegroundColor Red
    Write-Host "Skipping compaction" -ForegroundColor Yellow
    exit 1
}

# Compact VHDX
Write-Host "Compacting ext4.vhdx..." -ForegroundColor Yellow
try {
    $result = Optimize-VHD -Path $ubuntuVhdx.FullName -Mode Full -ErrorVariable err
    if ($err) {
        Write-Host "Optimize-VHD warning/error: $err" -ForegroundColor Yellow
    }
    $sizeAfter = $ubuntuVhdx.Length / 1GB
    Write-Host ("ext4.vhdx compacted: {0:N2} GB -> {1:N2} GB (saved {2:N2} GB)" -f $sizeBefore, $sizeAfter, ($sizeBefore - $sizeAfter))
    
    $cAfter = (Get-PSDrive C).Free / 1GB
    Write-Host ""
    Write-Host "=== Summary ===" -ForegroundColor Magenta
    Write-Host ("C: free after: {0:N2} GB" -f $cAfter)
    Write-Host ("ext4.vhdx saved: {0:N2} GB" -f ($sizeBefore - $sizeAfter))
} catch {
    Write-Host "Failed to compact: $_" -ForegroundColor Red
}