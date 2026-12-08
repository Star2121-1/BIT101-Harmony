$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
$dir = 'F:\Agent_Work\BIT-102\harmony\BIT101-harmony\evidence\g07-device-20261208'
function Dump($n) {
  $c = & $HDC shell uitest dumpLayout 2>&1 | Out-String
  if ($c -match 'saved to:(\S+)') { & $HDC file recv $Matches[1].Trim() (Join-Path $dir ($n + '.json')) 2>&1 | Out-Null }
}
# currently on About page, toggle OFF, no 检查完成 text. Verify manual button works.
# manual 检查更新 button [87,404][329,512] center (208,458)
& $HDC shell uitest uiInput click 208 458 2>&1 | Out-Null
Start-Sleep -Seconds 4
Dump '25-g09-manual-click' | Out-Null
'DONE'
