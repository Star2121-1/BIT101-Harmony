$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
$dir = 'F:\Agent_Work\BIT-102\harmony\BIT101-harmony\evidence\g07-device-20261208'
function Dump($n) {
  $c = & $HDC shell uitest dumpLayout 2>&1 | Out-String
  if ($c -match 'saved to:(\S+)') {
    $jp = Join-Path $dir ($n + '.json')
    & $HDC file recv $Matches[1].Trim() $jp 2>&1 | Out-Null
  }
}
# force-stop WeChat to avoid focus steal
& $HDC shell aa force-stop com.tencent.wechat 2>&1 | Out-Null
Start-Sleep -Seconds 1
# app foreground
& $HDC shell aa start -a EntryAbility -b cn.bit101.next 2>&1 | Out-Null
Start-Sleep -Seconds 3
# 我 tab
& $HDC shell uitest uiInput click 918 2651 2>&1 | Out-Null
Start-Sleep -Seconds 2
# gear
& $HDC shell uitest uiInput click 1152 216 2>&1 | Out-Null
Start-Sleep -Seconds 2
Dump '23-settings' | Out-Null
# tap 关于 card [80,2407][1124,2462] center (600,2434)
& $HDC shell uitest uiInput click 600 2434 2>&1 | Out-Null
Start-Sleep -Seconds 3
Dump '23-about' | Out-Null
& $HDC shell uitest screenCap -p /data/local/tmp/g07-23.png 2>&1 | Out-Null
& $HDC file recv /data/local/tmp/g07-23.png (Join-Path $dir '23-about.png') 2>&1 | Out-Null
'DONE'
