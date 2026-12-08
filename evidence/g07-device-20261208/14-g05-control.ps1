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
# fresh session
& $HDC shell aa force-stop cn.bit101.next 2>&1 | Out-Null
Start-Sleep -Seconds 2
& $HDC shell aa start -a EntryAbility -b cn.bit101.next 2>&1 | Out-Null
Start-Sleep -Seconds 6
& $HDC shell uitest uiInput click 306 2651 2>&1 | Out-Null   # 图
Start-Sleep -Seconds 3
Dump '14-map' | Out-Null
# CONTROL: tap campus 乡 button [33,421][202,590] center (117,505) -> expect tip 已切换到...乡
& $HDC shell uitest uiInput click 117 505 2>&1 | Out-Null
Start-Sleep -Milliseconds 900
Dump '14-control-campus' | Out-Null
"CONTROL done (campus 乡 tapped)"
# open slider panel
& $HDC shell uitest uiInput click 117 302 2>&1 | Out-Null
Start-Sleep -Seconds 1
Dump '14-panel-open' | Out-Null
# try drags in the panel's visible band y=2600..2650, x=67..1157 avoiding nav bar (y<2674)
$attempts = @(
  @(67,2630,612,2630), @(612,2630,67,2630),
  @(67,2610,612,2610), @(67,2650,612,2650),
  @(67,2620,1157,2620)
)
$i=0
foreach ($a in $attempts) {
  $i++
  & $HDC shell uitest uiInput drag $a[0] $a[1] $a[2] $a[3] 2>&1 | Out-Null
  Start-Sleep -Milliseconds 700
  Dump ("14-drag-$i") | Out-Null
}
& $HDC shell uitest screenCap -p /data/local/tmp/g07-14.png 2>&1 | Out-Null
& $HDC file recv /data/local/tmp/g07-14.png (Join-Path $dir '14-after-drags.png') 2>&1 | Out-Null
'DONE'
