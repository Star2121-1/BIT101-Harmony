$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
$dir = 'F:\Agent_Work\BIT-102\harmony\BIT101-harmony\evidence\g07-device-20261208'
function Snap($n) {
  $c = & $HDC shell uitest dumpLayout 2>&1 | Out-String
  if ($c -match 'saved to:(\S+)') { & $HDC file recv $Matches[1].Trim() (Join-Path $dir ($n + '.json')) 2>&1 | Out-Null; "SNAP $n OK" }
  else { "SNAP $n FAIL $c" }
}
# fresh start: go to map then open settings FAB
& $HDC shell aa force-stop cn.bit101.next 2>&1 | Out-Null
Start-Sleep -Seconds 2
& $HDC shell aa start -a EntryAbility -b cn.bit101.next 2>&1 | Out-Null
Start-Sleep -Seconds 6
& $HDC shell uitest uiInput click 306 2651 2>&1 | Out-Null   # 图 tab
Start-Sleep -Seconds 3
& $HDC shell uitest uiInput click 117 302 2>&1 | Out-Null    # settings FAB
Start-Sleep -Seconds 2
Snap '05-slider-vis'
& $HDC shell uitest screenCap -p /data/local/tmp/g07-slidervis.png 2>&1 | Out-Null
& $HDC file recv /data/local/tmp/g07-slidervis.png (Join-Path $dir '05-slider-vis.png') 2>&1 | Out-Null
'SHOT OK'
'DONE'
