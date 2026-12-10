# Quick Cleanup Script
$logFile = "D:/DevOptimizer/logs/quick-cleanup.log"
function Log($message) {
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    "$timestamp $message" | Out-File -FilePath $logFile -Append
    Write-Host "$message"
}

Log "=== Quick Cleanup Started ==="
$before = [math]::Round((Get-PSDrive C).Free / 1GB, 2)
Log "C: free before: $before GB"

# User temp - use explicit null check
$tempPath = $env:TEMP
$size = $null
try {
    $sizeResult = Get-ChildItem $tempPath -Recurse -Force -ErrorAction SilentlyContinue | Measure-Object Length -Sum
    $size = $sizeResult.Sum
    # Defensive: ensure $size is a single numeric value, not an array
    if ($size -is [array]) { $size = $size[0] }
    $size = [double]($size)  # Ensure proper type for division
    if ($size -gt 0) {
        Get-ChildItem $tempPath -Recurse -Force -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
        Log "User temp cleaned: -" + [math]::Round($size/1MB,1) + " MB"
    } else {
        Log "User temp: already clean (0 MB)"
    }
} catch {
    Log "User temp: skipped - $_"
}

# Recycle bin
try {
    Clear-RecycleBin -Force -ErrorAction Stop
    Log "Recycle Bin emptied"
} catch {
    Log "Recycle Bin: skipped"
}

$after = [math]::Round((Get-PSDrive C).Free / 1GB, 2)
Log "C: free after: $after GB"
Log "Freed: " + [math]::Round($after-$before,2) + " GB"
Log "=== Quick Cleanup Complete ==="

exit 0