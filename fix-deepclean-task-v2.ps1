# Fix DeepClean-Elevated task settings
$task = Get-ScheduledTask -TaskPath '\DevOptimizer\' -TaskName 'DeepClean-Elevated'
$settings = $task.Settings

Write-Host "Current settings:" -ForegroundColor Cyan
Write-Host "  StartWhenAvailable: $($settings.StartWhenAvailable)"
Write-Host "  WakeToRun: $($settings.WakeToRun)"

# Create new settings object with required changes
$newSettings = New-Object -ComObject "Schedule.Service"
$newSettings = $settings

# Use Set-ScheduledTask to update settings
Set-ScheduledTask -TaskName $task.TaskName -TaskPath $task.TaskPath -Settings @{
    StartWhenAvailable = $true
    WakeToRun = $true
}

Write-Host ""
Write-Host "Settings updated:" -ForegroundColor Green
$updatedTask = Get-ScheduledTask -TaskPath '\DevOptimizer\' -TaskName 'DeepClean-Elevated'
$updatedSettings = $updatedTask.Settings
Write-Host "  StartWhenAvailable: $($updatedSettings.StartWhenAvailable)"
Write-Host "  WakeToRun: $($updatedSettings.WakeToRun)"