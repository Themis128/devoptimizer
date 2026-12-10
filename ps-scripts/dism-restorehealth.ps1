# DISM RestoreHealth Script
# Fixes Windows component store issues before cleanup

Write-Host "=== DISM RestoreHealth ===" -ForegroundColor Cyan
Write-Host "Checking elevation..." -ForegroundColor Yellow

# Check if elevated
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

if (-not $isAdmin) {
    Write-Host "NOT ELEVATED - DISM RestoreHealth requires administrator privileges" -ForegroundColor Red
    Write-Host "Please run from an elevated PowerShell prompt" -ForegroundColor Yellow
    exit 1
}

Write-Host "Running as Administrator - OK" -ForegroundColor Green
Write-Host ""
Write-Host "Starting DISM /Online /Cleanup-Image /RestoreHealth" -ForegroundColor Yellow
Write-Host "This may take 10-15 minutes..." -ForegroundColor Yellow
Write-Host ""

Start-Transcript -Path "D:/DevOptimizer/logs/dism-restorehealth.log" -Append

try {
    $result = Dism /Online /Cleanup-Image /RestoreHealth
    $exitCode = $LASTEXITCODE
    
    Write-Host ""
    Write-Host "DISM completed with exit code: $exitCode" -ForegroundColor Green
    
    if ($exitCode -eq 0) {
        Write-Host "DISM RestoreHealth completed successfully" -ForegroundColor Green
        exit 0
    } else {
        Write-Host "DISM RestoreHealth completed with errors (exit code: $exitCode)" -ForegroundColor Yellow
        exit $exitCode
    }
} catch {
    Write-Host "DISM RestoreHealth failed: $_" -ForegroundColor Red
    exit 1
} finally {
    Stop-Transcript
}