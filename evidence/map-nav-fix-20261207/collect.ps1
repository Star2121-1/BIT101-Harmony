$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
$dir = 'F:\Agent_Work\BIT-102\harmony\BIT101-harmony\evidence\map-nav-fix-20261207'

function Snap($n) {
  $c = & $HDC shell uitest dumpLayout 2>&1 | Out-String
  if ($c -match 'saved to:(\S+)') {
    & $HDC file recv $Matches[1].Trim() (Join-Path $dir ($n + '.json')) 2>&1 | Out-Null
    "SNAP $n OK"
  } else {
    "SNAP $n FAIL $c"
  }
}

& $HDC shell aa force-stop cn.bit101.next 2>&1 | Out-Null
Start-Sleep -Seconds 2
& $HDC shell aa start -a EntryAbility -b cn.bit101.next 2>&1 | Out-Null
Start-Sleep -Seconds 5

# 第一次：打开课程详情 → 点「在地图查看」
& $HDC shell uitest uiInput click 219 924 2>&1 | Out-Null
Start-Sleep -Milliseconds 900
Snap '00-detail-before'
& $HDC shell uitest uiInput click 1005 2098 2>&1 | Out-Null
Start-Sleep -Seconds 1
Snap '01-first-click'
Start-Sleep -Seconds 2
Snap '01b-first-later'

# 回到课表 → 第二次同样操作
& $HDC shell uitest uiInput click 120 2651 2>&1 | Out-Null
Start-Sleep -Seconds 1
Snap '02-back-schedule'
& $HDC shell uitest uiInput click 219 924 2>&1 | Out-Null
Start-Sleep -Milliseconds 900
Snap '03-second-detail'
& $HDC shell uitest uiInput click 1005 2098 2>&1 | Out-Null
Start-Sleep -Seconds 1
Snap '04-second-click'
& $HDC shell uitest screenCap -p /data/local/tmp/mr-final.png 2>&1 | Out-Null
& $HDC file recv /data/local/tmp/mr-final.png (Join-Path $dir '04-second-click.png') 2>&1 | Out-Null
'COLLECT_DONE'
