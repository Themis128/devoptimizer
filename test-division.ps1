$tempPath = $env:TEMP
$sizeResult = Get-ChildItem $tempPath -Recurse -Force -ErrorAction SilentlyContinue | Measure-Object Length -Sum
$size = $sizeResult.Sum

# Test 1: Direct division if not array
if ($size -is [array]) {
    Write-Host "Is array, taking first element"
    $size = $size[0]
}
$test1 = $size / 1MB
Write-Host "Test 1 direct: $test1"

# Test 2: String concatenation
$message = "Test 2: " + [math]::Round($size/1MB,1) + " MB"
Write-Host $message

# Test 3: Same line as in original
$log = "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') User temp cleaned: -" + [math]::Round($size/1MB,1) + " MB"
Write-Host $log