Get-ScheduledTask -TaskPath "\DevOptimizer\" -ErrorAction SilentlyContinue | Select-Object TaskName, TaskPath; if (-not $?) { Write-Host "No tasks found in DevOptimizer path" }
