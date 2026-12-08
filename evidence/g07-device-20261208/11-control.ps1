$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
$dir = 'F:\Agent_Work\BIT-102\harmony\BIT101-harmony\evidence\g07-device-20261208'
function HasPanel($n) {
  $c = & $HDC shell uitest dumpLayout 2>&1 | Out-String
  if ($c -match 'saved to:(\S+)') {
    $jp = Join-Path $dir ($n + '.json')
    & $HDC file recv $Matches[1].Trim() $jp 2>&1 | Out-Null
    $txt = [System.IO.File]::ReadAllText($jp)
    if ($txt.Contains('缩放倍率')) { return 'PANEL_OPEN' } else { return 'PANEL_CLOSED' }
  }
  return 'DUMP_FAIL'
}
"start: " + (HasPanel '11-control-start')
# control: click × close button. Its bounds [1036,2654][1158,2741], center (1097,2697) is in nav bar zone.
# try upper part y=2660 (within app content, right side away from nav bar center buttons x 274..949)
& $HDC shell uitest uiInput click 1097 2660 2>&1 | Out-Null
Start-Sleep -Milliseconds 800
"after ×click(1097,2660): " + (HasPanel '11-control-xclick')
'DONE'
