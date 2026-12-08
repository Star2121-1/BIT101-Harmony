$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
$dir = 'F:\Agent_Work\BIT-102\harmony\BIT101-harmony\evidence\g07-device-20261208'
function Dump($n) {
  $c = & $HDC shell uitest dumpLayout 2>&1 | Out-String
  if ($c -match 'saved to:(\S+)') {
    $jp = Join-Path $dir ($n + '.json')
    & $HDC file recv $Matches[1].Trim() $jp 2>&1 | Out-Null
  }
}
# ensure app foreground + map
& $HDC shell aa start -a EntryAbility -b cn.bit101.next 2>&1 | Out-Null
Start-Sleep -Seconds 2
Dump '16-before' | Out-Null
# CONTROL: tap campus 村 [33,623][202,792] center (117,707) -- current is 良乡, so tip should change
& $HDC shell uitest uiInput click 117 707 2>&1 | Out-Null
Start-Sleep -Seconds 2
Dump '16-control-cun' | Out-Null
"CONTROL: tapped 村 campus"
# G07-14: tap ODbL attribution [649,2288][1179,2332] center (914,2310)
& $HDC shell uitest uiInput click 914 2310 2>&1 | Out-Null
Start-Sleep -Seconds 4
Dump '16-after-attrib' | Out-Null
& $HDC shell uitest screenCap -p /data/local/tmp/g07-16.png 2>&1 | Out-Null
& $HDC file recv /data/local/tmp/g07-16.png (Join-Path $dir '16-after-attrib.png') 2>&1 | Out-Null
# what is foreground now?
& $HDC shell "dumpsys ability | grep -iE 'focused|foreground' | head -5" 2>&1 | Out-String
'DONE'
