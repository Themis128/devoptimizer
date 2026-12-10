$logFile = "D:/DevOptimizer/logs/test-cleanup-v2.log"
$tempPath = $env:TEMP

# Start fresh log
"$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') === Test Cleanup V2 Started ===" | Out-File -FilePath $logFile

# Measure directly
try {
    $sizeResult = Get-ChildItem $tempPath -Recurse -Force -ErrorAction SilentlyContinue | Measure-Object Length -Sum
    $sum = $sizeResult.Sum
    
    # Handle potential array return
    if ($sum -is [array]) {
        $sum = $sum[0]
    }
    
    # Ensure it's a number
    if ($null -ne $sum -and $sum -isnot [double]) {
        $sum = [double]$sum
    }
    
    if ($sum -gt 0) {
        $mb = [math]::Round($sum / 1MB, 1)
        "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') Size: $sum bytes ($mb MB)" | Out-File -FilePath $logFile -Append
        "Attempting cleanup..."
    } else {
        "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') Already clean (0 MB)" | Out-File -FilePath $logFile -Append
    }
} catch {
    "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') ERROR: $_" | Out-File -FilePath $logFile -Append
    $_.Exception.StackTrace | Out-File -FilePath $logFile -Append
}