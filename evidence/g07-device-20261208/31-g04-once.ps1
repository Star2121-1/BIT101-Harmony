$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
$dir = 'F:\Agent_Work\BIT-102\harmony\BIT101-harmony\evidence\g07-device-20261208'
function Dump($n) {
  $c = & $HDC shell uitest dumpLayout 2>&1 | Out-String
  if ($c -match 'saved to:(\S+)') { & $HDC file recv $Matches[1].Trim() (Join-Path $dir ($n + '.json')) 2>&1 | Out-Null }
}
& $HDC shell aa force-stop com.tencent.wechat 2>&1 | Out-Null
& $HDC shell aa force-stop com.huawei.hmos.browser 2>&1 | Out-Null
# fresh restart
& $HDC shell aa force-stop cn.bit101.next 2>&1 | Out-Null
Start-Sleep -Seconds 2
& $HDC shell aa start -a EntryAbility -b cn.bit101.next 2>&1 | Out-Null
Start-Sleep -Seconds 6
Dump '31-home' | Out-Null
# 课表 tab (1st) x~102,y~2651
& $HDC shell uitest uiInput click 102 2651 2>&1 | Out-Null
Start-Sleep -Seconds 2
# open course detail: click 文萃楼I404 block ~[158,1093][281,1165] center (219,1129) - but alpha.68 report used (219,924) for 操作系统
& $HDC shell uitest uiInput click 219 924 2>&1 | Out-Null
Start-Sleep -Seconds 1
Dump '31-detail' | Out-Null
# click 在地图查看 (from prior report: 1005,2098; FAB fix moved button)
& $HDC shell uitest uiInput click 1005 2098 2>&1 | Out-Null
Start-Sleep -Seconds 3
Dump '31-after-locate' | Out-Null
& $HDC shell uitest screenCap -p /data/local/tmp/g07-31a.png 2>&1 | Out-Null
& $HDC file recv /data/local/tmp/g07-31a.png (Join-Path $dir '31-after-locate.png') 2>&1 | Out-Null
# switch away to 网 tab (x=510), then back to 图 (x=306)
& $HDC shell uitest uiInput click 510 2651 2>&1 | Out-Null
Start-Sleep -Seconds 2
Dump '31-switched-away' | Out-Null
& $HDC shell uitest uiInput click 306 2651 2>&1 | Out-Null
Start-Sleep -Seconds 3
Dump '31-back-to-map' | Out-Null
& $HDC shell uitest screenCap -p /data/local/tmp/g07-31b.png 2>&1 | Out-Null
& $HDC file recv /data/local/tmp/g07-31b.png (Join-Path $dir '31-back-to-map.png') 2>&1 | Out-Null
'DONE'
