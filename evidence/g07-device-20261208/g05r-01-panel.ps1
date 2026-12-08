$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
$dir = 'F:\Agent_Work\BIT-102\harmony\BIT101-harmony\evidence\g07-device-20261208'
function Snap($n) {
  $c = & $HDC shell uitest dumpLayout 2>&1 | Out-String
  if ($c -match 'saved to:(\S+)') {
    & $HDC file recv $Matches[1].Trim() (Join-Path $dir ($n + '.json')) 2>&1 | Out-Null
    "SNAP $n OK remote=$($Matches[1].Trim())"
  } else { "SNAP $n FAIL $c" }
}
# fresh session, alpha.71
& $HDC shell aa force-stop cn.bit101.next 2>&1 | Out-Null
Start-Sleep -Seconds 2
& $HDC shell aa start -a EntryAbility -b cn.bit101.next 2>&1 | Out-Null
Start-Sleep -Seconds 6
"FOREGROUND after start:"
& $HDC shell dumpsys activity activities 2>&1 | Select-String -Pattern 'cn.bit101.next' | Select-Object -First 2 | ForEach-Object { $_.Line.Trim() }
# 图 tab
& $HDC shell uitest uiInput click 306 2651 2>&1 | Out-Null
Start-Sleep -Seconds 3
Snap 'g05r-map-entry'
# settings FAB
& $HDC shell uitest uiInput click 117 302 2>&1 | Out-Null
Start-Sleep -Seconds 2
Snap 'g05r-panel'
& $HDC shell uitest screenCap -p /data/local/tmp/g05r-panel.png 2>&1 | Out-Null
& $HDC file recv /data/local/tmp/g05r-panel.png (Join-Path $dir 'g05r-panel.png') 2>&1 | Out-Null
"SHOT g05r-panel OK"
'DONE'
