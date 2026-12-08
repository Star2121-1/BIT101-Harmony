$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
$dir = 'F:\Agent_Work\BIT-102\harmony\BIT101-harmony\evidence\g07-device-20261208'
function GetScale($n) {
  $c = & $HDC shell uitest dumpLayout 2>&1 | Out-String
  if ($c -match 'saved to:(\S+)') {
    & $HDC file recv $Matches[1].Trim() (Join-Path $dir ($n + '.json')) 2>&1 | Out-Null
  }
}
& $HDC shell aa start -a EntryAbility -b cn.bit101.next 2>&1 | Out-Null
Start-Sleep -Seconds 2
# panel should already be open from last run (state persisted in-process); ensure by checking
GetScale '05-scale-before-drag'
# Try drag at various y candidates: from x=150 to x=900 (span), read back label
foreach ($y in @(2668, 2700, 2720, 2640, 2600)) {
  & $HDC shell uitest uiInput drag 150 $y 900 $y 2>&1 | Out-String
  Start-Sleep -Milliseconds 700
  GetScale ("05-drag-y" + $y)
  "DRAG at y=$y done"
}
'DONE'
