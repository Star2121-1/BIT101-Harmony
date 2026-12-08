$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
$dir = 'F:\Agent_Work\BIT-102\harmony\BIT101-harmony\evidence\g07-device-20261208'
function Dump($n) {
  $c = & $HDC shell uitest dumpLayout 2>&1 | Out-String
  if ($c -match 'saved to:(\S+)') { & $HDC file recv $Matches[1].Trim() (Join-Path $dir ($n + '.json')) 2>&1 | Out-Null }
}
& $HDC shell aa force-stop com.tencent.wechat 2>&1 | Out-Null
# currently on About page; go back to settings
& $HDC shell uitest uiInput click 51 30 2>&1 | Out-Null   # 返回 (top-left of About)
Start-Sleep -Seconds 2
Dump '27-back-settings' | Out-Null
# tap 空教室查询设置
& $HDC shell uitest uiInput click 600 1570 2>&1 | Out-Null
Start-Sleep -Seconds 2
Dump '27-classroom' | Out-Null
# toggle ON by clicking toggle center (1097,410)
& $HDC shell uitest uiInput click 1097 410 2>&1 | Out-Null
Start-Sleep -Seconds 1
Dump '27-g01-restored' | Out-Null
& $HDC file recv /data/app/el2/100/base/cn.bit101.next/preferences/bit101_prefs (Join-Path $dir 'bit101_prefs.final') 2>&1 | Out-Null
'DONE'
