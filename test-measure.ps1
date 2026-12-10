$tempPath = $env:TEMP
$sizeResult = Get-ChildItem $tempPath -Recurse -Force -ErrorAction SilentlyContinue | Measure-Object Length -Sum
Write-Host "Sum: $($sizeResult.Sum)"
Write-Host "SumType: $($sizeResult.Sum.GetType().FullName)"
Write-Host "IsArray: $($sizeResult.Sum -is [array])"

# Test division
$size = $sizeResult.Sum
if ($size -is [array]) { $size = $size[0] }
$size = [double]($size)
Write-Host "Final size: $size"
Write-Host "Division result: $($size / 1MB)"