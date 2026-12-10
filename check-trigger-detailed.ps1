$t = Get-ScheduledTask -TaskPath '\DevOptimizer\' -TaskName 'DeepClean-Elevated'
$t.Triggers | Select-Object -Property * | Format-List