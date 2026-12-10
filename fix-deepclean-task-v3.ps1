# Fix DeepClean-Elevated task settings
# This script properly modifies the task XML to add StartWhenAvailable and WakeToRun

# First, get the current task and export it
$task = Get-ScheduledTask -TaskPath '\DevOptimizer\' -TaskName 'DeepClean-Elevated'
$xml = [xml](Export-ScheduledTask -TaskPath '\DevOptimizer\' -TaskName 'DeepClean-Elevated')

# Display current settings
Write-Host "Current settings:" -ForegroundColor Cyan
Write-Host "  StartWhenAvailable: $($xml.Task.Settings.StartWhenAvailable)"
Write-Host "  WakeToRun: $($xml.Task.Settings.WakeToRun)"

# Modify settings - add StartWhenAvailable and WakeToRun
$settings = $xml.Task.Settings

# Add StartWhenAvailable if not present
if (-not $settings.StartWhenAvailable) {
    $startWhenAvailable = $xml.CreateElement("StartWhenAvailable")
    $startWhenAvailable.InnerText = "true"
    $settings.AppendChild($startWhenAvailable)
}

# Add WakeToRun if not present
if (-not $settings.WakeToRun) {
    $wakeToRun = $xml.CreateElement("WakeToRun")
    $wakeToRun.InnerText = "true"
    $settings.AppendChild($wakeToRun)
}

# Save modified XML to file
$xmlPath = 'D:\DevOptimizer\deepclean-modified.xml'
$xml.Save($xmlPath)
Write-Host "Modified XML saved to: $xmlPath" -ForegroundColor Green

# Remove the old task
Unregister-ScheduledTask -TaskName 'DeepClean-Elevated' -TaskPath '\DevOptimizer\' -Confirm:$false
Write-Host "Old task unregistered" -ForegroundColor Green

# Register the new task from modified XML
# Use Get-Content -Raw to get the entire file as a string, then parse as XML
$xmlString = Get-Content $xmlPath -Raw
$newXml = [xml]$xmlString
Register-ScheduledTask -TaskName 'DeepClean-Elevated' -TaskPath '\DevOptimizer\' -Xml $newXml.Task.OuterXml
Write-Host "New task registered with updated settings" -ForegroundColor Green

# Verify the changes
Write-Host ""
Write-Host "Updated settings:" -ForegroundColor Cyan
$updatedTask = Get-ScheduledTask -TaskPath '\DevOptimizer\' -TaskName 'DeepClean-Elevated'
$updatedSettings = $updatedTask.Settings
Write-Host "  StartWhenAvailable: $($updatedSettings.StartWhenAvailable)"
Write-Host "  WakeToRun: $($updatedSettings.WakeToRun)"

Write-Host ""
Write-Host "Task settings updated successfully!" -ForegroundColor Green