$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
$dir = 'F:\Agent_Work\BIT-102\harmony\BIT101-harmony\evidence\g07-device-20261208'
function ScaleOf($n) {
  $c = & $HDC shell uitest dumpLayout 2>&1 | Out-String
  if ($c -match 'saved to:(\S+)') {
    $jp = Join-Path $dir ($n + '.json')
    & $HDC file recv $Matches[1].Trim() $jp 2>&1 | Out-Null
    $txt = Get-Content $jp -Raw -Encoding UTF8
    if ($txt -match '缩放倍率\s*([0-9.]+)') { return $Matches[1] }
    return 'NO_PANEL'
  }
  return 'DUMP_FAIL'
}
# ensure app foreground, panel open (do NOT aa start to avoid reset)
"before=" + (ScaleOf '09-tap-before')
# Try TAP (not drag) at candidate points; ArkUI Slider may jump thumb on tap
$pts = @(
  @(600,2669), @(600,2660), @(300,2669), @(900,2669),
  @(600,2672), @(200,2672), @(1000,2672)
)
$i=0
foreach ($p in $pts) {
  $i++
  & $HDC shell uitest uiInput click $p[0] $p[1] 2>&1 | Out-Null
  Start-Sleep -Milliseconds 500
  $v = ScaleOf ("09-tap-$i-xy" + $p[0] + "-" + $p[1])
  "tap[$i] xy=$($p[0]),$($p[1]) => scale=$v"
}
'DONE'
