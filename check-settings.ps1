$task = Get-ScheduledTask -TaskPath '\DevOptimizer\' -TaskName 'DeepClean-Elevated'
$settings = $task.Settings
$settings | Select-Object @{n='StartWhenAvailable';e={$_.StartWhenAvailable}}, 
                         @{n='WakeToRun';e={$_.WakeToRun}},
                         @{n='Enabled';e={$_.Enabled}},
                         @{n='DisallowStartIfOnBatteries';e={$_.DisallowStartIfOnBatteries}} |
    Format-List

Write-Host "---" 
Write-Host "Trigger details:"
$task.Triggers | Format-List *