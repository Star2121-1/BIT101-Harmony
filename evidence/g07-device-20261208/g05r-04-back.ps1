$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
$dir = 'F:\Agent_Work\BIT-102\harmony\BIT101-harmony\evidence\g07-device-20261208'
function Snap($n) {
  $c = & $HDC shell uitest dumpLayout 2>&1 | Out-String
  if ($c -match 'saved to:(\S+)') {
    & $HDC file recv $Matches[1].Trim() (Join-Path $dir ($n + '.json')) 2>&1 | Out-Null
    "SNAP $n OK"
  } else { "SNAP $n FAIL $c" }
}
& $HDC shell aa start -a EntryAbility -b cn.bit101.next 2>&1 | Out-Null
Start-Sleep -Seconds 2
# switch away to 网 tab (x=510), then back to 图 (x=306)
& $HDC shell uitest uiInput click 510 2651 2>&1 | Out-Null
Start-Sleep -Seconds 2
Snap 'g05r-switched-to-net'
& $HDC shell uitest uiInput click 306 2651 2>&1 | Out-Null
Start-Sleep -Seconds 2
Snap 'g05r-back-map-closed'
# reopen settings panel to read persisted scale
& $HDC shell uitest uiInput click 117 302 2>&1 | Out-Null
Start-Sleep -Seconds 2
Snap 'g05r-back'
& $HDC shell uitest screenCap -p /data/local/tmp/g05r-back.png 2>&1 | Out-Null
& $HDC file recv /data/local/tmp/g05r-back.png (Join-Path $dir 'g05r-back.png') 2>&1 | Out-Null
"SHOT g05r-back OK"
'DONE'
