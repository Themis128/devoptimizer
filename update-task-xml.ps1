# Export the task to XML
$taskXml = schtasks.exe /Query /TN "\DevOptimizer\DeepClean-Elevated" /XML 2>&1

# The XML output is mixed with error message. Let's use PowerShell's native export
Export-ScheduledTask -TaskPath '\DevOptimizer\' -TaskName 'DeepClean-Elevated' | 
    Set-Content 'D:\DevOptimizer\deepclean-backup.xml' -Encoding UTF8

# Read the XML
[xml]$xml = Get-Content 'D:\DevOptimizer\deepclean-backup.xml'

# Modify settings - add StartWhenAvailable and WakeToRun
$settings = $xml.Task.Settings[0]
if (-not $settings.StartWhenAvailable) {
    $startWhenAvailable = $xml.CreateElement("StartWhenAvailable")
    $startWhenAvailable.InnerText = "true"
    $settings.AppendChild($startWhenAvailable)
}
if (-not $settings.WakeToRun) {
    $wakeToRun = $xml.CreateElement("WakeToRun")
    $wakeToRun.InnerText = "true"
    $settings.AppendChild($wakeToRun)
}

# Save modified XML
$xml.Save('D:\DevOptimizer\deepclean-modified.xml')

# Remove the old task
Unregister-ScheduledTask -TaskName 'DeepClean-Elevated' -TaskPath '\DevOptimizer\' -Confirm:$false

# Register the new task from modified XML
Register-ScheduledTask -TaskName 'DeepClean-Elevated' -TaskPath '\DevOptimizer\' -Xml ([xml](Get-Content 'D:\DevOptimizer\deepclean-modified.xml' -Raw)).Task.OuterXml

Write-Host "Task settings updated successfully" -ForegroundColor Green