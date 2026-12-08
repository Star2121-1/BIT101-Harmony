$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
$dir = 'F:\Agent_Work\BIT-102\harmony\BIT101-harmony\evidence\g07-device-20261208'
function Dump($n) {
  $c = & $HDC shell uitest dumpLayout 2>&1 | Out-String
  if ($c -match 'saved to:(\S+)') { & $HDC file recv $Matches[1].Trim() (Join-Path $dir ($n + '.json')) 2>&1 | Out-Null }
}
& $HDC shell aa force-stop com.huawei.hmos.browser 2>&1 | Out-Null
& $HDC shell aa force-stop com.tencent.wechat 2>&1 | Out-Null
Start-Sleep -Seconds 1
& $HDC shell aa force-stop cn.bit101.next 2>&1 | Out-Null
Start-Sleep -Seconds 2
& $HDC shell aa start -a EntryAbility -b cn.bit101.next 2>&1 | Out-Null
Start-Sleep -Seconds 6
Dump '30-home' | Out-Null
# tap 网 tab x~510
& $HDC shell uitest uiInput click 510 2651 2>&1 | Out-Null
Start-Sleep -Seconds 6
Dump '30-net-tab' | Out-Null
& $HDC shell uitest screenCap -p /data/local/tmp/g07-30.png 2>&1 | Out-Null
& $HDC file recv /data/local/tmp/g07-30.png (Join-Path $dir '30-net-tab.png') 2>&1 | Out-Null
'DONE'
