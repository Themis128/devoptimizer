Get-ScheduledTask -TaskPath '\DevOptimizer\' | ForEach-Object {
    $info = Get-ScheduledTaskInfo -InputObject $_
    Write-Host "Task: $($_.TaskName)"
    Write-Host "  State: $($_.State)"
    Write-Host "  LastRunTime: $($info.LastRunTime)"
    Write-Host "  NextRunTime: $($info.NextRunTime)"
    Write-Host ""
}