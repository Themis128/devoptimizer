$tempPath = $env:TEMP
$logFile = 'D:/DevOptimizer/logs/quick-cleanup.log'

$timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
"$timestamp === Quick Cleanup Started ===" | Out-File -FilePath $logFile -Append

$before = [math]::Round((Get-PSDrive C).Free / 1GB, 2)
"$timestamp C: free before: $before GB" | Out-File -FilePath $logFile -Append

$sizeResult = Get-ChildItem $tempPath -Recurse -Force -ErrorAction SilentlyContinue | Measure-Object Length -Sum
$size = $sizeResult.Sum

if ($size) {
    $freed = [math]::Round($size/1MB,1)
    Get-ChildItem $tempPath -Recurse -Force -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
    "$timestamp User temp cleaned: -$freed MB" | Out-File -FilePath $logFile -Append
} else {
    "$timestamp User temp: already clean (0 MB)" | Out-File -FilePath $logFile -Append
}

Clear-RecycleBin -Force
"$timestamp Recycle Bin emptied" | Out-File -FilePath $logFile -Append

$after = [math]::Round((Get-PSDrive C).Free / 1GB, 2)
"$timestamp C: free after: $after GB" | Out-File -FilePath $logFile -Append
"$timestamp Freed: " + [math]::Round($after-$before,2) + ' GB' | Out-File -FilePath $logFile -Append
"$timestamp === Quick Cleanup Complete ===" | Out-File -FilePath $logFile -Append