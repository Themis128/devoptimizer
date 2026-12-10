$t = Get-ScheduledTask -TaskPath '\DevOptimizer\' -TaskName 'DeepClean-Elevated'
$t.Triggers | Format-List *