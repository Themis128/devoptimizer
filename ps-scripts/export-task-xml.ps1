# Export DeepClean-Elevated task XML
$xmlPath = "D:\DevOptimizer\deepclean-current.xml"
schtasks.exe /Query /TN "DevOptimizer\DeepClean-Elevated" /XML 2>&1 | Out-File -FilePath $xmlPath -Encoding Unicode
Write-Host "Exported task XML to $xmlPath"