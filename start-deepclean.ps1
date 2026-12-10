Start-ScheduledTask -TaskPath '\DevOptimizer\' -TaskName 'DeepClean-Elevated'
Write-Host "Task started at $(Get-Date)" -ForegroundColor Green