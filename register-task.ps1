# Create the XML content for the DeepClean-Elevated task
$xmlContent = @'
<?xml version="1.0" encoding="UTF-16"?>
<Task version="1.2" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task">
  <RegistrationInfo>
    <Date>2026-11-17T13:42:21</Date>
    <Author>OFFICE\tbaltzakis</Author>
    <URI>\DevOptimizer\DeepClean-Elevated</URI>
  </RegistrationInfo>
  <Principals>
    <Principal id="Author">
      <UserId>S-1-5-21-486103825-3846941666-1414135869-1001</UserId>
      <LogonType>InteractiveToken</LogonType>
      <RunLevel>HighestAvailable</RunLevel>
    </Principal>
  </Principals>
  <Settings>
    <DisallowStartIfOnBatteries>true</DisallowStartIfOnBatteries>
    <StopIfGoingOnBatteries>true</StopIfGoingOnBatteries>
    <MultipleInstancesPolicy>IgnoreNew</MultipleInstancesPolicy>
    <StartWhenAvailable>true</StartWhenAvailable>
    <WakeToRun>true</WakeToRun>
    <IdleSettings>
      <Duration>PT10M</Duration>
      <WaitTimeout>PT1H</WaitTimeout>
      <StopOnIdleEnd>true</StopOnIdleEnd>
      <RestartOnIdle>false</RestartOnIdle>
    </IdleSettings>
  </Settings>
  <Triggers>
    <CalendarTrigger>
      <StartBoundary>2026-11-17T04:00:00</StartBoundary>
      <Enabled>true</Enabled>
      <ScheduleByMonth>
        <Months>
          <January />
          <February />
          <March />
          <April />
          <May />
          <June />
          <July />
          <August />
          <September />
          <October />
          <November />
          <December />
        </Months>
        <DaysOfMonth>
          <Day>1</Day>
        </DaysOfMonth>
      </ScheduleByMonth>
    </CalendarTrigger>
  </Triggers>
  <Actions Context="Author">
    <Exec>
      <Command>C:\Windows\System32\conhost.exe</Command>
      <Arguments>--headless powershell.exe -NoProfile -ExecutionPolicy Bypass -File D:\DevOptimizer\scripts\admin-cleanup-elevated.ps1 -SkipVhdx</Arguments>
    </Exec>
  </Actions>
</Task>
'@

# Write XML to file
$xmlPath = 'D:\DevOptimizer\deepclean-final.xml'
$xmlContent | Out-File -FilePath $xmlPath -Encoding Unicode
Write-Host "XML file created at: $xmlPath" -ForegroundColor Green

# Register the task
Register-ScheduledTask -TaskName 'DeepClean-Elevated' -TaskPath '\DevOptimizer\' -Xml ([xml](Get-Content $xmlPath -Raw)).Task.OuterXml -Force
Write-Host "Task registered successfully!" -ForegroundColor Green

# Verify
$task = Get-ScheduledTask -TaskPath '\DevOptimizer\' -TaskName 'DeepClean-Elevated'
$settings = $task.Settings
Write-Host "`nTask settings:" -ForegroundColor Cyan
Write-Host "  StartWhenAvailable: $($settings.StartWhenAvailable)"
Write-Host "  WakeToRun: $($settings.WakeToRun)"
Write-Host "  LastRunTime: $($settings.LastRunTime)"
if ($settings.NextRunTime) {
    Write-Host "  NextRunTime: $($settings.NextRunTime)"
}

# Show task status
$taskInfo = schtasks /Query /TN "DevOptimizer\DeepClean-Elevated" /V
Write-Host "`nTask status:" -ForegroundColor Cyan
$taskInfo | Write-Host