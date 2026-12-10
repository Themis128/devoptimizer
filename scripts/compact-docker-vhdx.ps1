# Compact docker_data.vhdx after Docker prune
param(
    [switch]$IncludeUbuntu
)

$ErrorActionPreference = 'Continue'

# Docker data path
$dockerData = "$env:LOCALAPPDATA\Docker\wsl\disk\docker_data.vhdx"
$ubuntuVhdx = "C:\WSL\Ubuntu-24.04\ext4.vhdx"

Write-Host "=== Docker VHDX Compaction ===" -ForegroundColor Cyan

# Check docker_data.vhdx
if (Test-Path $dockerData) {
    $sizeBefore = (Get-Item $dockerData).Length / 1GB
    Write-Host "docker_data.vhdx before: $([math]::Round($sizeBefore, 2)) GB" -ForegroundColor Yellow
} else {
    Write-Host "docker_data.vhdx not found at $dockerData" -ForegroundColor Red
    exit 1
}

# Terminate docker-desktop
Write-Host "Terminating docker-desktop..." -ForegroundColor Gray
wsl.exe --terminate docker-desktop 2>&1 | Out-Null
Start-Sleep 5

# Check if docker_data.vhdx is locked
function Test-Locked($path) {
    try {
        $fs = [System.IO.File]::Open($path, 'Open', 'ReadWrite', 'None')
        $fs.Close()
        return $false
    } catch {
        return $true
    }
}

$waited = 0
while (Test-Locked $dockerData -and $waited -lt 60) {
    Start-Sleep 2
    $waited += 2
}

if (Test-Locked $dockerData) {
    Write-Host "docker_data.vhdx still locked after ${waited}s, skipped" -ForegroundColor Yellow
} else {
    Write-Host "Compacting docker_data.vhdx..." -ForegroundColor Cyan
    Optimize-VHD -Path $dockerData -Mode Full
    $sizeAfter = (Get-Item $dockerData).Length / 1GB
    Write-Host "docker_data.vhdx after: $([math]::Round($sizeAfter, 2)) GB (-$([math]::Round($sizeBefore - $sizeAfter, 2)) GB)" -ForegroundColor Green
}

# Optional Ubuntu compaction
if ($IncludeUbuntu) {
    Write-Host "`nShutting down all WSL distros..." -ForegroundColor Gray
    wsl.exe --shutdown
    Start-Sleep 5
    
    if (Test-Path $ubuntuVhdx) {
        $ubuntuSizeBefore = (Get-Item $ubuntuVhdx).Length / 1GB
        Write-Host "Ubuntu ext4.vhdx before: $([math]::Round($ubuntuSizeBefore, 2)) GB" -ForegroundColor Yellow
        Optimize-VHD -Path $ubuntuVhdx -Mode Full
        $ubuntuSizeAfter = (Get-Item $ubuntuVhdx).Length / 1GB
        Write-Host "Ubuntu ext4.vhdx after: $([math]::Round($ubuntuSizeAfter, 2)) GB (-$([math]::Round($ubuntuSizeBefore - $ubuntuSizeAfter, 2)) GB)" -ForegroundColor Green
    } else {
        Write-Host "Ubuntu ext4.vhdx not found at $ubuntuVhdx" -ForegroundColor DarkGray
    }
}

Write-Host "`n=== Compaction Complete ===" -ForegroundColor Cyan