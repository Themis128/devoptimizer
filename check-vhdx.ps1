# Check VHDX sizes
$dockerVhdx = "C:\Users\TBALTZakis\AppData\Local\Docker\wsl\disk\docker_data.vhdx"
$ubuntuVhdx = "C:\WSL\Ubuntu-24.04\ext4.vhdx"

Write-Host "=== VHDX Size Check ===" -ForegroundColor Cyan

if (Test-Path $dockerVhdx) {
    $size = (Get-Item $dockerVhdx).Length
    Write-Host "docker_data.vhdx: $([math]::Round($size/1GB, 2)) GB" -ForegroundColor Yellow
} else {
    Write-Host "docker_data.vhdx not found" -ForegroundColor Red
}

if (Test-Path $ubuntuVhdx) {
    $size = (Get-Item $ubuntuVhdx).Length
    Write-Host "Ubuntu ext4.vhdx: $([math]::Round($size/1GB, 2)) GB" -ForegroundColor Yellow
} else {
    Write-Host "Ubuntu ext4.vhdx not found" -ForegroundColor Red
}

# Check C: drive
$cdrive = Get-PSDrive C
Write-Host "C: Drive Free: $([math]::Round($cdrive.Free/1GB, 2)) GB of $($cdrive.Used/1GB) GB used" -ForegroundColor Cyan

Write-Host "=== Check Complete ===" -ForegroundColor Cyan