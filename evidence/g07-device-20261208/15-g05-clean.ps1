$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
$dir = 'F:\Agent_Work\BIT-102\harmony\BIT101-harmony\evidence\g07-device-20261208'
function Dump($n) {
  $c = & $HDC shell uitest dumpLayout 2>&1 | Out-String
  if ($c -match 'saved to:(\S+)') {
    $jp = Join-Path $dir ($n + '.json')
    & $HDC file recv $Matches[1].Trim() $jp 2>&1 | Out-Null
  }
}
& $HDC shell aa force-stop cn.bit101.next 2>&1 | Out-Null
Start-Sleep -Seconds 2
& $HDC shell aa start -a EntryAbility -b cn.bit101.next 2>&1 | Out-Null
Start-Sleep -Seconds 6
& $HDC shell uitest uiInput click 306 2651 2>&1 | Out-Null   # 图
Start-Sleep -Seconds 3
Dump '15-map'
& $HDC shell uitest uiInput click 117 302 2>&1 | Out-Null    # settings FAB
Start-Sleep -Seconds 2
Dump '15-panel'
# immediate screenshot, no other taps
& $HDC shell uitest screenCap -p /data/local/tmp/g07-15.png 2>&1 | Out-Null
& $HDC file recv /data/local/tmp/g07-15.png (Join-Path $dir '15-panel.png') 2>&1 | Out-Null
'DONE'
