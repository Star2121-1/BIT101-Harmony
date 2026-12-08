$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
$dir = 'F:\Agent_Work\BIT-102\harmony\BIT101-harmony\evidence\g07-device-20261208'
function Dump($n) {
  $c = & $HDC shell uitest dumpLayout 2>&1 | Out-String
  if ($c -match 'saved to:(\S+)') {
    $jp = Join-Path $dir ($n + '.json')
    & $HDC file recv $Matches[1].Trim() $jp 2>&1 | Out-Null
  }
}
# on About page: toggle OFF by clicking Toggle center (1090,587)
& $HDC shell uitest uiInput click 1090 587 2>&1 | Out-Null
Start-Sleep -Seconds 1
Dump '24-g09-toggled-off' | Out-Null
# pull prefs to confirm disk write
& $HDC file recv /data/app/el2/100/base/cn.bit101.next/preferences/bit101_prefs (Join-Path $dir 'bit101_prefs.after_g09off') 2>&1 | Out-Null
# force-stop + restart
& $HDC shell aa force-stop cn.bit101.next 2>&1 | Out-Null
Start-Sleep -Seconds 2
& $HDC shell aa start -a EntryAbility -b cn.bit101.next 2>&1 | Out-Null
Start-Sleep -Seconds 6
# re-enter About: 我 tab -> gear -> 关于
& $HDC shell uitest uiInput click 918 2651 2>&1 | Out-Null
Start-Sleep -Seconds 2
& $HDC shell uitest uiInput click 1152 216 2>&1 | Out-Null
Start-Sleep -Seconds 2
& $HDC shell uitest uiInput click 600 2434 2>&1 | Out-Null
Start-Sleep -Seconds 4
Dump '24-g09-after-restart' | Out-Null
'DONE'
