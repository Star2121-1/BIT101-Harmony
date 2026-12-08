param([string]$Out = 'bit101_prefs.before')
$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
$dir = 'F:\Agent_Work\BIT-102\harmony\BIT101-harmony\evidence\g07-device-20261208'
$dest = Join-Path $dir $Out
& $HDC file recv /data/app/el2/100/base/cn.bit101.next/preferences/bit101_prefs $dest 2>&1 | Out-String
if (Test-Path $dest) { "PULLED $Out size=$((Get-Item $dest).Length)" } else { "PULL FAIL $Out" }
'DONE'
