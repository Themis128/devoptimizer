# Debug temp files that might cause issues
$tempPath = $env:TEMP
$items = Get-ChildItem $tempPath -Recurse -Force -ErrorAction SilentlyContinue

Write-Host "Checking for potentially problematic files..."
$problematic = $items | Where-Object {
    $_.Name -match '[:]' -or
    $_.Name -match '\.$' -or
    $_.Name -match '\.$' -or
    $_.Attributes -match 'ReparsePoint'
}

Write-Host "Problematic items count: $($problematic.Count)"
if ($problematic) {
    $problematic | Select-Object -First 10 | ForEach-Object { Write-Host $_.FullName }
}

# Try the actual pattern step by step
Write-Host "`nTrying Measure-Object step by step..."
try {
    $items2 = Get-ChildItem $tempPath -Recurse -Force -ErrorAction SilentlyContinue
    Write-Host "Items found: $($items2.Count)"
    
    $measure = $items2 | Measure-Object Length -Sum
    Write-Host "Measure result: $($measure.Sum)"
    Write-Host "Measure type: $($measure.Sum.GetType().Name)"
    
    # Try division
    $divResult = $measure.Sum / 1MB
    Write-Host "Division result: $divResult"
} catch {
    Write-Host "ERROR: $_"
    Write-Host "Error type: $($_.Exception.GetType().Name)"
}

# Try the exact original pattern
Write-Host "`nTrying original pattern..."
try {
    $size = (Get-ChildItem $tempPath -Recurse -Force -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum
    Write-Host "Size: $size"
    $result = $size/1MB
    Write-Host "Division result: $result"
} catch {
    Write-Host "ERROR with original pattern: $_"
}