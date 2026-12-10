# Admin Cleanup Elevated Runner
# This script runs the canonical admin cleanup with elevation
$ErrorActionPreference = 'Stop'

$scriptPath = 'D:/DevOptimizer/scripts/admin-cleanup-elevated.ps1'

# Check if already elevated
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

if ($isAdmin) {
    Write-Host "Running admin cleanup with elevated privileges..." -ForegroundColor Cyan
    & $scriptPath
} else {
    Write-Host "Requesting elevation for admin cleanup..." -ForegroundColor Yellow
    Write-Host "Please accept the UAC prompt to continue..." -ForegroundColor Yellow
    
    # Start elevated PowerShell - this will trigger UAC
    Start-Process -FilePath 'pwsh.exe' -ArgumentList "-NoProfile", "-ExecutionPolicy", "Bypass", "-Command", "& `"$scriptPath`"" -Verb RunAs -Wait
}

exit $LASTEXITCODE