$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
$dir = 'F:\Agent_Work\BIT-102\harmony\BIT101-harmony\evidence\g07-device-20261208'
& $HDC shell aa start -a EntryAbility -b cn.bit101.next 2>&1 | Out-Null
Start-Sleep -Seconds 2
& $HDC shell uitest uiInput click 918 2651 2>&1 | Out-Null   # 我
Start-Sleep -Seconds 2
& $HDC shell uitest screenCap -p /data/local/tmp/g07-18.png 2>&1 | Out-Null
& $HDC file recv /data/local/tmp/g07-18.png (Join-Path $dir '18-me.png') 2>&1 | Out-Null
'DONE'
