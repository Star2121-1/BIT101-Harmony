$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
$dir = 'F:\Agent_Work\BIT-102\harmony\BIT101-harmony\evidence\g07-device-20261208'
function Snap($n) {
  $c = & $HDC shell uitest dumpLayout 2>&1 | Out-String
  if ($c -match 'saved to:(\S+)') {
    & $HDC file recv $Matches[1].Trim() (Join-Path $dir ($n + '.json')) 2>&1 | Out-Null
    "SNAP $n OK"
  } else { "SNAP $n FAIL $c" }
}
# ensure app foreground
& $HDC shell aa start -a EntryAbility -b cn.bit101.next 2>&1 | Out-Null
Start-Sleep -Seconds 2
# click 图 tab (2nd of 6): x~306, y~2651
& $HDC shell uitest uiInput click 306 2651 2>&1 | Out-String
Start-Sleep -Seconds 3
Snap '05-map-initial'
# screenshot
& $HDC shell uitest screenCap -p /data/local/tmp/g07-map.png 2>&1 | Out-Null
& $HDC file recv /data/local/tmp/g07-map.png (Join-Path $dir '05-map-initial.png') 2>&1 | Out-Null
'DONE'
