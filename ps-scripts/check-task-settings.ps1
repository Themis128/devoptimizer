# Check DeepClean-Elevated task settings
$task = schtasks.exe /Query /TN "DevOptimizer\DeepClean-Elevated" /V /FO LIST
Write-Host $task