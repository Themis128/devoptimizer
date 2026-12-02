[CmdletBinding()]
param(
  [Parameter(Mandatory=$true)]
  [string]$FileName,
  [int]$MaxFileBytes = 200MB
)

$ErrorActionPreference = 'Continue'

function Find-Bytes {
  param([byte[]]$Haystack, [byte[]]$Needle, [int]$Limit = 20)
  $hits = @()
  if (-not $Haystack -or -not $Needle -or $Needle.Length -eq 0 -or $Haystack.Length -lt $Needle.Length) { return $hits }
  for ($i = 0; $i -le $Haystack.Length - $Needle.Length -and $hits.Count -lt $Limit; $i++) {
    $match = $true
    for ($j = 0; $j -lt $Needle.Length; $j++) {
      if ($Haystack[$i + $j] -ne $Needle[$j]) { $match = $false; break }
    }
    if ($match) { $hits += $i }
  }
  return $hits
}

Write-Output "=== Local file presence check for '$FileName' ==="
$searchRoots = @(
  [Environment]::GetFolderPath('Desktop'),
  [Environment]::GetFolderPath('MyDocuments'),
  (Join-Path $env:USERPROFILE 'Downloads'),
  (Join-Path $env:USERPROFILE 'OneDrive'),
  $env:TEMP
) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -Unique

$found = foreach ($root in $searchRoots) {
  Get-ChildItem -LiteralPath $root -Recurse -Force -File -Filter $FileName -ErrorAction SilentlyContinue |
    Select-Object FullName, Length, CreationTime, LastWriteTime
}
if ($found) { $found | Format-List } else { Write-Output 'none' }

Write-Output "`n=== Print/spool artifact check ==="
$spool = Join-Path $env:SystemRoot 'System32\spool\PRINTERS'
if (Test-Path $spool) {
  Get-ChildItem -LiteralPath $spool -Force -ErrorAction SilentlyContinue | Select-Object FullName, Length, LastWriteTime
} else { Write-Output 'spool directory unavailable' }

Write-Output "`n=== OneDrive sync telemetry references (path/offset only; no content printed) ==="
$oneDriveBases = @(
  (Join-Path $env:LOCALAPPDATA 'Microsoft\OneDrive\logs'),
  (Join-Path $env:LOCALAPPDATA 'Microsoft\OneDrive\settings')
) | Where-Object { Test-Path $_ }

$utf8 = [Text.Encoding]::UTF8.GetBytes($FileName)
$utf16 = [Text.Encoding]::Unicode.GetBytes($FileName)
$hits = foreach ($base in $oneDriveBases) {
  Get-ChildItem -LiteralPath $base -Recurse -Force -File -ErrorAction SilentlyContinue |
    Where-Object { $_.Length -le $MaxFileBytes } |
    ForEach-Object {
      $file = $_
      try {
        $bytes = [IO.File]::ReadAllBytes($file.FullName)
        foreach ($hit in (Find-Bytes -Haystack $bytes -Needle $utf8 -Limit 3)) {
          [pscustomobject]@{ Path=$file.FullName; Offset=$hit; Encoding='utf8'; Size=$file.Length; LastWriteTime=$file.LastWriteTime }
        }
        foreach ($hit in (Find-Bytes -Haystack $bytes -Needle $utf16 -Limit 3)) {
          [pscustomobject]@{ Path=$file.FullName; Offset=$hit; Encoding='utf16le'; Size=$file.Length; LastWriteTime=$file.LastWriteTime }
        }
      } catch {}
    }
}
if ($hits) { $hits | Format-Table -AutoSize } else { Write-Output 'none' }
