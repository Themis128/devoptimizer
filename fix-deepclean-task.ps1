# Fix DeepClean-Elevated task settings
$task = Get-ScheduledTask -TaskPath '\DevOptimizer\' -TaskName 'DeepClean-Elevated'
$settings = $task.Settings

Write-Host "Current settings:" -ForegroundColor Cyan
Write-Host "  StartWhenAvailable: $($settings.StartWhenAvailable)"
Write-Host "  WakeToRun: $($settings.WakeToRun)"

# Set the required settings
Register-ScheduledTask -TaskName $task.TaskName -TaskPath $task.TaskPath -InputObject $task -Settings @{
    StartWhenAvailable = $true
    WakeToRun = $true
    DisallowStartIfOnBatteries = $settings.DisallowStartIfOnBatteries
    StopIfGoingOnBatteries = $settings.StopIfGoingOnBatteries
}

Write-Host ""
Write-Host "Settings updated:" -ForegroundColor Green
$updatedTask = Get-ScheduledTask -TaskPath '\DevOptimizer\' -TaskName 'DeepClean-Elevated'
$updatedSettings = $updatedTask.Settings
Write-Host "  StartWhenAvailable: $($updatedSettings.StartWhenAvailable)"
Write-Host "  WakeToRun: $($updatedSettings.WakeToRun)"

# Show trigger info
Write-Host ""
Write-Host "Trigger configuration:" -ForegroundColor Cyan
$updatedTask.Triggers | Format-List Enabled, StartBoundary, Repetition