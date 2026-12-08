$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
$dir = 'F:\Agent_Work\BIT-102\harmony\BIT101-harmony\evidence\g07-device-20261208'
function Dump($n) {
  $c = & $HDC shell uitest dumpLayout 2>&1 | Out-String
  if ($c -match 'saved to:(\S+)') { & $HDC file recv $Matches[1].Trim() (Join-Path $dir ($n + '.json')) 2>&1 | Out-Null }
}
& $HDC shell aa force-stop com.tencent.wechat 2>&1 | Out-Null
# fresh restart to home
& $HDC shell aa force-stop cn.bit101.next 2>&1 | Out-Null
Start-Sleep -Seconds 2
& $HDC shell aa start -a EntryAbility -b cn.bit101.next 2>&1 | Out-Null
Start-Sleep -Seconds 6
& $HDC shell uitest uiInput click 918 2651 2>&1 | Out-Null   # 我
Start-Sleep -Seconds 2
& $HDC shell uitest uiInput click 1152 216 2>&1 | Out-Null  # gear
Start-Sleep -Seconds 2
& $HDC shell uitest uiInput click 600 1570 2>&1 | Out-Null  # 空教室查询设置
Start-Sleep -Seconds 2
Dump '28-classroom-before' | Out-Null
# toggle ON (currently false): click (1097,410)
& $HDC shell uitest uiInput click 1097 410 2>&1 | Out-Null
Start-Sleep -Seconds 1
Dump '28-classroom-after' | Out-Null
& $HDC file recv /data/app/el2/100/base/cn.bit101.next/preferences/bit101_prefs (Join-Path $dir 'bit101_prefs.final2') 2>&1 | Out-Null
'DONE'
