$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
$dir = 'F:\Agent_Work\BIT-102\harmony\BIT101-harmony\evidence\g07-device-20261208'
function Dump($n) {
  $c = & $HDC shell uitest dumpLayout 2>&1 | Out-String
  if ($c -match 'saved to:(\S+)') {
    $jp = Join-Path $dir ($n + '.json')
    & $HDC file recv $Matches[1].Trim() $jp 2>&1 | Out-Null
  }
}
function FocusOK() {
  $c = & $HDC shell uitest dumpLayout 2>&1 | Out-String
  if ($c -match 'saved to:(\S+)') {
    $c = & $HDC file recv $Matches[1].Trim() (Join-Path $dir '_focus.json') 2>&1 | Out-String
    $txt = [System.IO.File]::ReadAllText((Join-Path $dir '_focus.json'))
    return $txt.Contains('cn.bit101.next')
  }
  return $false
}
# force app foreground
& $HDC shell aa start -a EntryAbility -b cn.bit101.next 2>&1 | Out-Null
Start-Sleep -Seconds 3
"focus after aa start: $(FocusOK)"
# go to 我 tab
& $HDC shell uitest uiInput click 918 2651 2>&1 | Out-Null
Start-Sleep -Seconds 2
Dump '22-me' | Out-Null
"focus after 我 tab: $(FocusOK)"
# gear
& $HDC shell uitest uiInput click 1152 216 2>&1 | Out-Null
Start-Sleep -Seconds 2
Dump '22-settings' | Out-Null
"focus after gear: $(FocusOK)"
# 空教室查询设置
& $HDC shell uitest uiInput click 600 1570 2>&1 | Out-Null
Start-Sleep -Seconds 3
Dump '22-classroom-settings' | Out-Null
'DONE'
