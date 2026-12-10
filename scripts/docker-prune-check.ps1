# Check VHDX sizes and run Docker prune commands
Write-Host "=== Docker Pruning and VHDX Size Check ===" -ForegroundColor Cyan

# Check current C: drive space
$cDrive = Get-PSDrive C
Write-Host "C: Drive Free Space: $([math]::Round($cDrive.Free / 1GB, 2)) GB" -ForegroundColor Yellow

# Check docker_data.vhdx size if it exists
$dockerVhdx = "C:\WSL\docker_data.vhdx"
if (Test-Path $dockerVhdx) {
    $sizeBytes = (Get-Item $dockerVhdx).Length
    Write-Host "docker_data.vhdx Size: $([math]::Round($sizeBytes / 1GB, 2)) GB" -ForegroundColor Yellow
} else {
    Write-Host "docker_data.vhdx not found at $dockerVhdx" -ForegroundColor Red
}

# Check ext4.vhdx size
$ext4Vhdx = "$env:LOCALAPPDATA\Packages\CanonicalGroupLimited.UbuntuonWindows_79rhkp1fndgsc\LocalState\ext4.vhdx"
if (Test-Path $ext4Vhdx) {
    $sizeBytes = (Get-Item $ext4Vhdx).Length
    Write-Host "ext4.vhdx Size: $([math]::Round($sizeBytes / 1GB, 2)) GB" -ForegroundColor Yellow
} else {
    # Try alternate location
    $ext4Vhdx = "C:\WSL\ext4.vhdx"
    if (Test-Path $ext4Vhdx) {
        $sizeBytes = (Get-Item $ext4Vhdx).Length
        Write-Host "ext4.vhdx Size: $([math]::Round($sizeBytes / 1GB, 2)) GB" -ForegroundColor Yellow
    } else {
        Write-Host "ext4.vhdx not found" -ForegroundColor Red
    }
}

# Run Docker prune commands
Write-Host "`n=== Running Docker Prune Commands ===" -ForegroundColor Cyan

Write-Host "Running: docker builder prune -af" -ForegroundColor Gray
docker builder prune -af 2>&1 | Select-Object -Last 1

Write-Host "Running: docker container prune -f" -ForegroundColor Gray
docker container prune -f 2>&1 | Select-Object -Last 1

Write-Host "Running: docker image prune -f" -ForegroundColor Gray
docker image prune -f 2>&1 | Select-Object -Last 1

Write-Host "Running: docker system df" -ForegroundColor Gray
docker system df

# Check if docker_data.vhdx is still locked by Docker Desktop
Write-Host "`n=== Checking VHDX Lock Status ===" -ForegroundColor Cyan
$dockerVhdxHandle = Get-Process -ErrorAction SilentlyContinue | ForEach-Object {
    try {
        $handleResult = & handle.exe -p $_.Id 2>$null | Select-String "docker_data"
        if ($handleResult) { $handleResult }
    } catch {}
} | Out-String
if ($dockerVhdxHandle) {
    Write-Host "docker_data.vhdx is locked by processes:" -ForegroundColor Red
    $dockerVhdxHandle
} else {
    Write-Host "docker_data.vhdx appears to be unlocked" -ForegroundColor Green
}

Write-Host "`n=== Docker Prune Complete ===" -ForegroundColor Cyan