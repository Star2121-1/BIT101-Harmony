$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
$dir = 'F:\Agent_Work\BIT-102\harmony\BIT101-harmony\evidence\g07-device-20261208'
function Snap($n) {
  $c = & $HDC shell uitest dumpLayout 2>&1 | Out-String
  if ($c -match 'saved to:(\S+)') {
    & $HDC file recv $Matches[1].Trim() (Join-Path $dir ($n + '.json')) 2>&1 | Out-Null
    "SNAP $n OK"
  } else { "SNAP $n FAIL $c" }
}
# hard kill + restart (cross-process reload)
& $HDC shell aa force-stop cn.bit101.next 2>&1 | Out-Null
Start-Sleep -Seconds 2
& $HDC shell aa start -a EntryAbility -b cn.bit101.next 2>&1 | Out-Null
Start-Sleep -Seconds 6
Snap 'g05r-after-restart-home'
& $HDC shell uitest uiInput click 306 2651 2>&1 | Out-Null
Start-Sleep -Seconds 3
Snap 'g05r-restart-map'
& $HDC shell uitest uiInput click 117 302 2>&1 | Out-Null
Start-Sleep -Seconds 2
Snap 'g05r-restart'
& $HDC shell uitest screenCap -p /data/local/tmp/g05r-restart.png 2>&1 | Out-Null
& $HDC file recv /data/local/tmp/g05r-restart.png (Join-Path $dir 'g05r-restart.png') 2>&1 | Out-Null
"SHOT g05r-restart OK"
'DONE'
