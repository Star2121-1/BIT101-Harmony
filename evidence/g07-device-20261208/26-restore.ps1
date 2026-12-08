$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
$dir = 'F:\Agent_Work\BIT-102\harmony\BIT101-harmony\evidence\g07-device-20261208'
function Dump($n) {
  $c = & $HDC shell uitest dumpLayout 2>&1 | Out-String
  if ($c -match 'saved to:(\S+)') { & $HDC file recv $Matches[1].Trim() (Join-Path $dir ($n + '.json')) 2>&1 | Out-Null }
}
# On About page, toggle auto-check back ON (default true)
& $HDC shell uitest uiInput click 1090 587 2>&1 | Out-Null
Start-Sleep -Seconds 1
Dump '26-g09-restored' | Out-Null
'g09 toggle restored ON'
# pull prefs to confirm
& $HDC file recv /data/app/el2/100/base/cn.bit101.next/preferences/bit101_prefs (Join-Path $dir 'bit101_prefs.restored') 2>&1 | Out-Null
'DONE'
