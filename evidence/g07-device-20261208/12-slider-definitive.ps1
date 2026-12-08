$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
$dir = 'F:\Agent_Work\BIT-102\harmony\BIT101-harmony\evidence\g07-device-20261208'
function DumpState($n) {
  $c = & $HDC shell uitest dumpLayout 2>&1 | Out-String
  if ($c -match 'saved to:(\S+)') {
    $jp = Join-Path $dir ($n + '.json')
    & $HDC file recv $Matches[1].Trim() $jp 2>&1 | Out-Null
    $txt = [System.IO.File]::ReadAllText($jp)
    $panel = if ($txt.Contains('缩放倍率')) { 'OPEN' } else { 'CLOSED' }
    $val = ''
    $idx = $txt.IndexOf('缩放倍率')
    if ($idx -ge 0) { $val = $txt.Substring($idx, [Math]::Min(14, $txt.Length - $idx)).Replace(' ','') }
    return "$panel $val"
  }
  return 'DUMPFAIL'
}
# fresh session
& $HDC shell aa force-stop cn.bit101.next 2>&1 | Out-Null
Start-Sleep -Seconds 2
& $HDC shell aa start -a EntryAbility -b cn.bit101.next 2>&1 | Out-Null
Start-Sleep -Seconds 6
& $HDC shell uitest uiInput click 306 2651 2>&1 | Out-Null   # 图 tab
Start-Sleep -Seconds 3
& $HDC shell uitest uiInput click 117 302 2>&1 | Out-Null    # settings FAB
Start-Sleep -Seconds 2
"panel after FAB: " + (DumpState '12-panel-open')
& $HDC shell uitest screenCap -p /data/local/tmp/g07-12.png 2>&1 | Out-Null
& $HDC file recv /data/local/tmp/g07-12.png (Join-Path $dir '12-panel-open.png') 2>&1 | Out-Null

# definitive drags; panel stays open (do NOT re-click FAB)
# try slider at y from 2660 down to 2740, avoiding nav-bar center buttons x 274..949 where possible
$attempts = @(
  @(120,2662,1100,2662), @(120,2670,1100,2670),
  @(60,2680,1150,2680),  @(60,2700,1150,2700),
  @(120,2720,1100,2720), @(120,2666,1100,2666)
)
$i=0
foreach ($a in $attempts) {
  $i++
  & $HDC shell uitest uiInput drag $a[0] $a[1] $a[2] $a[3] 2>&1 | Out-Null
  Start-Sleep -Milliseconds 900
  "drag[$i] $($a[0]),$($a[1])->$($a[2]),$($a[3]) : " + (DumpState ("12-drag-$i"))
}
'DONE'
