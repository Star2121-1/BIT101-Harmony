$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
$dir = 'F:\Agent_Work\BIT-102\harmony\BIT101-harmony\evidence\g07-device-20261208'
function Snap($n) {
  $c = & $HDC shell uitest dumpLayout 2>&1 | Out-String
  if ($c -match 'saved to:(\S+)') { & $HDC file recv $Matches[1].Trim() (Join-Path $dir ($n + '.json')) 2>&1 | Out-Null; "SNAP $n OK" }
  else { "SNAP $n FAIL $c" }
}
& $HDC shell aa start -a EntryAbility -b cn.bit101.next 2>&1 | Out-Null
Start-Sleep -Seconds 1
# click settings FAB to reveal slider: center of [33,218][202,387] = (117,302)
& $HDC shell uitest uiInput click 117 302 2>&1 | Out-String
Start-Sleep -Seconds 1
Snap '05-slider-open'
& $HDC shell uitest screenCap -p /data/local/tmp/g07-slider.png 2>&1 | Out-Null
& $HDC file recv /data/local/tmp/g07-slider.png (Join-Path $dir '05-slider-open.png') 2>&1 | Out-Null
'DONE'
