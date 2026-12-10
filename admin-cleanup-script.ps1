# Admin-level Windows 11 cleanup
Write-Host "=== Admin Cleanup Starting ===" -ForegroundColor Cyan

$before = (Get-PSDrive C).Free / 1GB
Write-Host ("C: free before: {0:N2} GB" -f $before)

# Stop Windows Update service to clear SoftwareDistribution
Write-Host "Stopping Windows Update service..." -ForegroundColor Yellow
Stop-Service wuauserv -ErrorAction SilentlyContinue
if (Test-Path "C:\Windows\SoftwareDistribution\Download\*") {
    Remove-Item "C:\Windows\SoftwareDistribution\Download\*" -Recurse -Force -ErrorAction SilentlyContinue
    Write-Host "Windows Update cache cleared" -ForegroundColor Green
}
Start-Service wuauserv -ErrorAction SilentlyContinue

# Stop Delivery Optimization service
Write-Host "Stopping Delivery Optimization service..." -ForegroundColor Yellow
Stop-Service dosvc -ErrorAction SilentlyContinue
if (Test-Path "C:\Windows\DeliveryOptimization\Download\*") {
    Remove-Item "C:\Windows\DeliveryOptimization\Download\*" -Recurse -Force -ErrorAction SilentlyContinue
    Write-Host "Delivery Optimization cache cleared" -ForegroundColor Green
}
Start-Service dosvc -ErrorAction SilentlyContinue

# SFC scan
Write-Host "Running SFC /scannow..." -ForegroundColor Yellow
sfc /scannow 2>&1 | Select-Object -Last 3 | ForEach-Object { Write-Host $_ }

# DISM component store cleanup
Write-Host "Running DISM /StartComponentCleanup..." -ForegroundColor Yellow
Dism /Online /Cleanup-Image /StartComponentCleanup /NoRestart 2>&1 | Select-Object -Last 3 | ForEach-Object { Write-Host $_ }

# Shadow copy cleanup (oldest)
Write-Host "Checking shadow copies..." -ForegroundColor Yellow
$shadowOutput = vssadmin list shadows 2>$null
if ($shadowOutput) {
    $shadowOutput | ForEach-Object { Write-Host $_ }
    vssadmin delete shadows /For=C: /Oldest /Quiet 2>$null | ForEach-Object { Write-Host $_ }
} else {
    Write-Host "No shadow copies found or access denied" -ForegroundColor DarkGray
}

$after = (Get-PSDrive C).Free / 1GB
Write-Host ""
Write-Host "=== Summary ===" -ForegroundColor Magenta
Write-Host ("C: free after: {0:N2} GB" -f $after)
Write-Host ("Freed: {0:N2} GB" -f ($after - $before))