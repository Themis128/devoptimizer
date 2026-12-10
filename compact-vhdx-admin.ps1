# Admin VHDX Compaction Script
# Compacts WSL ext4.vhdx and docker_data.vhdx

Write-Host "=== VHDX Compaction Starting ===" -ForegroundColor Cyan

# Check current free space
$before = (Get-PSDrive C).Free / 1GB
Write-Host ("C: free before: {0:N2} GB" -f $before)

# Define VHDX paths
$ubuntuVhdx = Get-ChildItem "C:\Users\*\AppData\Local\Packages\CanonicalGroupLimited.UbuntuonWindows*\LocalState\ext4.vhdx" -ErrorAction SilentlyContinue
$dockerVhdx = Get-ChildItem "C:\Users\Public\DockerDesktop\data\vms\0\docker_data.vhdx" -ErrorAction SilentlyContinue

# Function to compact a VHDX
function Compact-VHDX {
    param([string]$Path, [string]$Name)
    
    if (-not (Test-Path $Path)) {
        Write-Host "$Name not found at $Path" -ForegroundColor DarkGray
        return
    }
    
    $size = (Get-Item $Path).Length / 1GB
    Write-Host "$Name: {0:N2} GB" -f $size
    
    # Stop WSL first
    Write-Host "Stopping WSL..." -ForegroundColor Yellow
    wsl --shutdown 2>$null
    
    # Wait for WSL to stop
    Start-Sleep -Seconds 5
    
    # Kill vmmem processes
    Get-Process vmmemWSL -ErrorAction SilentlyContinue | Stop-Process -Force 2>$null
    Get-Process vmwp -ErrorAction SilentlyContinue | Stop-Process -Force 2>$null
    
    # Restart vmcompute service if needed
    Stop-Service vmcompute -ErrorAction SilentlyContinue
    Start-Service vmcompute -ErrorAction SilentlyContinue
    
    Write-Host "Compacting $Name..." -ForegroundColor Yellow
    try {
        Optimize-VHD -Path $Path -Mode Full 2>&1 | Select-Object -Last 3 | ForEach-Object { Write-Host $_ }
        $newSize = (Get-Item $Path).Length / 1GB
        Write-Host "$Name compacted: {0:N2} GB -> {1:N2} GB" -f $size, $newSize
        return $newSize - $size
    } catch {
        Write-Host "Failed to compact $Name: $_" -ForegroundColor Red
    }
}

$totalFreed = 0

# Compact Ubuntu ext4.vhdx
if ($ubuntuVhdx) {
    $freed = Compact-VHDX -Path $ubuntuVhdx.FullName -Name "Ubuntu ext4.vhdx"
    if ($freed) { $totalFreed += $freed }
}

# Compact docker_data.vhdx  
if ($dockerVhdx) {
    $freed = Compact-VHDX -Path $dockerVhdx.FullName -Name "docker_data.vhdx"
    if ($freed) { $totalFreed += $freed }
}

$after = (Get-PSDrive C).Free / 1GB
Write-Host ""
Write-Host "=== Summary ===" -ForegroundColor Magenta
Write-Host ("C: free after: {0:N2} GB" -f $after)
Write-Host ("VHDX freed: {0:N2} GB" -f $totalFreed)