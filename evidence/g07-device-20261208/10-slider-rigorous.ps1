$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
$dir = 'F:\Agent_Work\BIT-102\harmony\BIT101-harmony\evidence\g07-device-20261208'
function Dump($n) {
  $c = & $HDC shell uitest dumpLayout 2>&1 | Out-String
  if ($c -match 'saved to:(\S+)') {
    $jp = Join-Path $dir ($n + '.json')
    & $HDC file recv $Matches[1].Trim() $jp 2>&1 | Out-Null
    return $jp
  }
  return $null
}
function State($jp) {
  if (-not $jp) { return "NO_DUMP" }
  $txt = Get-Content $jp -Raw -Encoding UTF8
  $focus = if ($txt -match '"bundleName":\s*"([^"]+)"') { $Matches[1] } else { '?' }
  $scale = if ($txt -match '缩放倍率\s*([0-9.]+)') { $Matches[1] } else { 'NO_PANEL' }
  $map = if ($txt -match 'map.html') { 'MAP' } else { 'NOMAP' }
  return "focus=$focus scale=$scale $map"
}
# fresh session
& $HDC shell aa force-stop cn.bit101.next 2>&1 | Out-Null
Start-Sleep -Seconds 2
& $HDC shell aa start -a EntryAbility -b cn.bit101.next 2>&1 | Out-Null
Start-Sleep -Seconds 6
& $HDC shell uitest uiInput click 306 2651 2>&1 | Out-Null   # 图
Start-Sleep -Seconds 3
"after 图: " + (State (Dump '10-after-map'))
& $HDC shell uitest uiInput click 117 302 2>&1 | Out-Null    # settings FAB
Start-Sleep -Seconds 2
$jp = Dump '10-panel-open'
"panel open: " + (State $jp)
& $HDC shell uitest screenCap -p /data/local/tmp/g07-10.png 2>&1 | Out-Null
& $HDC file recv /data/local/tmp/g07-10.png (Join-Path $dir '10-panel-open.png') 2>&1 | Out-Null

# try horizontal drags at many y, left(120)->right(1080); re-open panel if closed
$yVals = @(2666,2660,2668,2656,2670,2672,2648,2680)
$i=0
foreach ($y in $yVals) {
  $i++
  # ensure panel still open
  $st = State (Dump ("10-pre-$i"))
  if ($st -match 'NO_PANEL') {
    & $HDC shell uitest uiInput click 117 302 2>&1 | Out-Null
    Start-Sleep -Milliseconds 600
  }
  & $HDC shell uitest uiInput drag 120 $y 1080 $y 2>&1 | Out-Null
  Start-Sleep -Milliseconds 900
  $st2 = State (Dump ("10-drag-$i-y" + $y))
  "drag[$i] y=$y => $st2"
}
'DONE'
