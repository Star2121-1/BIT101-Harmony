$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
$dir = 'F:\Agent_Work\BIT-102\harmony\BIT101-harmony\evidence\g07-device-20261208'
function Dump($n) {
  $c = & $HDC shell uitest dumpLayout 2>&1 | Out-String
  if ($c -match 'saved to:(\S+)') {
    $jp = Join-Path $dir ($n + '.json')
    & $HDC file recv $Matches[1].Trim() $jp 2>&1 | Out-Null
  }
}
# ensure app foreground
& $HDC shell aa start -a EntryAbility -b cn.bit101.next 2>&1 | Out-Null
Start-Sleep -Seconds 2
# tap gear in 我 top bar (1152,216)
& $HDC shell uitest uiInput click 1152 216 2>&1 | Out-Null
Start-Sleep -Seconds 3
Dump '19-settings-home' | Out-Null
& $HDC shell uitest screenCap -p /data/local/tmp/g07-19.png 2>&1 | Out-Null
& $HDC file recv /data/local/tmp/g07-19.png (Join-Path $dir '19-settings-home.png') 2>&1 | Out-Null
'DONE'
