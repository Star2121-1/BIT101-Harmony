$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
$dir = 'F:\Agent_Work\BIT-102\harmony\BIT101-harmony\evidence\g07-device-20261208'
function Dump($n) {
  $c = & $HDC shell uitest dumpLayout 2>&1 | Out-String
  if ($c -match 'saved to:(\S+)') {
    $jp = Join-Path $dir ($n + '.json')
    & $HDC file recv $Matches[1].Trim() $jp 2>&1 | Out-Null
  }
}
# we are on FreeClassroomSettingsPage. Toggle OFF by clicking checked toggle center (1097,410)
& $HDC shell uitest uiInput click 1097 410 2>&1 | Out-Null
Start-Sleep -Seconds 1
Dump '21-g01-toggled-off' | Out-Null
# force-stop + restart
& $HDC shell aa force-stop cn.bit101.next 2>&1 | Out-Null
Start-Sleep -Seconds 2
& $HDC shell aa start -a EntryAbility -b cn.bit101.next 2>&1 | Out-Null
Start-Sleep -Seconds 6
# navigate: 我 tab -> gear -> 空教室查询设置
& $HDC shell uitest uiInput click 918 2651 2>&1 | Out-Null   # 我
Start-Sleep -Seconds 2
& $HDC shell uitest uiInput click 1152 216 2>&1 | Out-Null  # gear
Start-Sleep -Seconds 2
& $HDC shell uitest uiInput click 600 1570 2>&1 | Out-Null  # 空教室查询设置
Start-Sleep -Seconds 3
Dump '21-g01-after-restart' | Out-Null
'DONE'
