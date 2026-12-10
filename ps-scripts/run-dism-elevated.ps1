# Check if elevated
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

if (-not $isAdmin) {
    # Request elevation via Start-Process with Verb RunAs
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = "C:\Windows\System32\Dism.exe"
    $psi.Arguments = "/Online /Cleanup-Image /RestoreHealth"
    $psi.Verb = "runas"
    $psi.UseShellExecute = $true
    
    try {
        $proc = [System.Diagnostics.Process]::Start($psi)
        $proc.WaitForExit()
        Write-Host "DISM completed with exit code: $($proc.ExitCode)"
    } catch {
        Write-Host "Elevation cancelled or failed: $_"
    }
    exit
}

Write-Host "Running DISM RestoreHealth (already elevated)..." -ForegroundColor Yellow
Start-Transcript -Path "D:/DevOptimizer/logs/dism-restorehealth.log" -Append
try {
    $result = C:\Windows\System32\Dism.exe /Online /Cleanup-Image /RestoreHealth
    $exitCode = $LASTEXITCODE
    Write-Host "DISM completed with exit code: $exitCode" -ForegroundColor Green
} catch {
    Write-Host "DISM failed: $_" -ForegroundColor Red
} finally {
    Stop-Transcript
}