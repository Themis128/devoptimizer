$t = Get-ScheduledTask -TaskPath '\DevOptimizer\' -TaskName 'DeepClean-Elevated'
Get-ScheduledTaskInfo -InputObject $t