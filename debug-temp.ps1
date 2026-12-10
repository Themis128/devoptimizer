$tempPath = $env:TEMP
$items = Get-ChildItem $tempPath -Recurse -Force -ErrorAction SilentlyContinue
Write-Host "Temp path: $tempPath"
Write-Host "Item count: $($items.Count)"
Write-Host "Item type: $($items.GetType().Name)"

$measure = $items | Measure-Object Length -Sum
Write-Host "Measure result type: $($measure.GetType().Name)"
Write-Host "Measure Sum type: $($measure.Sum.GetType().Name)"
Write-Host "Measure Sum value: $($measure.Sum)"

# Try the actual pattern from quick-cleanup
$size = (Get-ChildItem $tempPath -Recurse -Force -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum
Write-Host "Size value: $size"
Write-Host "Size type: $($size.GetType().Name)"