$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
$dir = 'F:\Agent_Work\BIT-102\harmony\BIT101-harmony\evidence\g07-device-20261208'
function State($n) {
  $c = & $HDC shell uitest dumpLayout 2>&1 | Out-String
  if ($c -match 'saved to:(\S+)') {
    $jp = Join-Path $dir ($n + '.json')
    & $HDC file recv $Matches[1].Trim() $jp 2>&1 | Out-Null
    return $jp
  }
  return $null
}
# panel already open from prior run; verify
State '13-before' | Out-Null
# tap at x=611 (3.0 position on a 67..1157 track) at several y; also left region x=200 (1.5 pos)
$pts = @(
  @(611,2660),@(611,2666),@(611,2670),@(611,2672),
  @(200,2700),@(200,2720),@(611,2685),@(611,2695)
)
$i=0
foreach ($p in $pts) {
  $i++
  & $HDC shell uitest uiInput click $p[0] $p[1] 2>&1 | Out-Null
  Start-Sleep -Milliseconds 700
  $jp = State ("13-tap-$i")
  "tap[$i] $($p[0]),$($p[1]) dumped=$($jp -ne $null)"
}
'DONE'
