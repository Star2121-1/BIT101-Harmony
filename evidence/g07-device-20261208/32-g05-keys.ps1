$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
$dir = 'F:\Agent_Work\BIT-102\harmony\BIT101-harmony\evidence\g07-device-20261208'
function DumpScale($n) {
  $c = & $HDC shell uitest dumpLayout 2>&1 | Out-String
  if ($c -match 'saved to:(\S+)') {
    $jp = Join-Path $dir ($n + '.json')
    & $HDC file recv $Matches[1].Trim() $jp 2>&1 | Out-Null
    $txt = [System.IO.File]::ReadAllText($jp)
    if ($txt.Contains('缩放倍率')) {
      $i = $txt.IndexOf('缩放倍率')
      $seg = $txt.Substring($i, [Math]::Min(20, $txt.Length - $i))
      return $seg
    }
    return 'NO_PANEL'
  }
  return 'DUMP_FAIL'
}
# fresh map + open panel
& $HDC shell aa force-stop com.tencent.wechat 2>&1 | Out-Null
& $HDC shell aa force-stop cn.bit101.next 2>&1 | Out-Null
Start-Sleep -Seconds 2
& $HDC shell aa start -a EntryAbility -b cn.bit101.next 2>&1 | Out-Null
Start-Sleep -Seconds 6
& $HDC shell uitest uiInput click 306 2651 2>&1 | Out-Null
Start-Sleep -Seconds 3
& $HDC shell uitest uiInput click 117 302 2>&1 | Out-Null
Start-Sleep -Seconds 2
"panel: " + (DumpScale '32-panel-open')
# keyEvent arrow-right x10 (slider arrow keys): keyID 2059? try common: 20=DPAD right? Harmony key codes: 2059? Try numeric 20 (KEYCODE_DPAD_RIGHT=20 on Harmony)
for ($j=0; $j -lt 4; $j++) {
  & $HDC shell uitest uiInput keyEvent 20 2>&1 | Out-Null
  Start-Sleep -Milliseconds 300
}
"after keyEvent 20 x4: " + (DumpScale '32-after-key20')
# try tab key 61 to focus then arrows
& $HDC shell uitest uiInput keyEvent 61 2>&1 | Out-Null
Start-Sleep -Milliseconds 300
for ($j=0; $j -lt 6; $j++) {
  & $HDC shell uitest uiInput keyEvent 20 2>&1 | Out-Null
  Start-Sleep -Milliseconds 200
}
"after tab+keyEvent20 x6: " + (DumpScale '32-after-tab-key20')
'DONE'
