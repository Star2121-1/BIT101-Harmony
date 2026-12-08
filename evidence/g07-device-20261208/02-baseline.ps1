$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
$dir = 'F:\Agent_Work\BIT-102\harmony\BIT101-harmony\evidence\g07-device-20261208'
& $HDC shell aa force-stop cn.bit101.next 2>&1 | Out-Null
Start-Sleep -Seconds 2
& $HDC shell aa start -a EntryAbility -b cn.bit101.next 2>&1 | Out-Null
Start-Sleep -Seconds 6
$c = & $HDC shell uitest dumpLayout 2>&1 | Out-String
if ($c -match 'saved to:(\S+)') {
  & $HDC file recv $Matches[1].Trim() (Join-Path $dir '00-baseline-home.json') 2>&1 | Out-Null
  "BASELINE SNAP OK"
} else { "BASELINE SNAP FAIL $c" }
'DONE'
