$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
$dir = 'F:\Agent_Work\BIT-102\harmony\BIT101-harmony\evidence\g07-device-20261208'
function Snap($n) {
  $c = & $HDC shell uitest dumpLayout 2>&1 | Out-String
  if ($c -match 'saved to:(\S+)') {
    & $HDC file recv $Matches[1].Trim() (Join-Path $dir ($n + '.json')) 2>&1 | Out-Null
    "SNAP $n OK"
  } else { "SNAP $n FAIL $c" }
}
# keep app foreground (do NOT force-stop: panel stays open)
& $HDC shell aa start -a EntryAbility -b cn.bit101.next 2>&1 | Out-Null
Start-Sleep -Seconds 2
Snap 'g05r-pre-drag'
# slider bounds [67,2385][1157,2520], y~2452; 3.0 of [1,5] -> x~612
& $HDC shell uitest uiInput drag 90 2452 612 2452 2>&1 | Out-Null
Start-Sleep -Seconds 1
Snap 'g05r-scale3'
& $HDC shell uitest screenCap -p /data/local/tmp/g05r-scale3.png 2>&1 | Out-Null
& $HDC file recv /data/local/tmp/g05r-scale3.png (Join-Path $dir 'g05r-scale3.png') 2>&1 | Out-Null
"SHOT g05r-scale3 OK"
'DONE'
