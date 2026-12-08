$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
$dir = 'F:\Agent_Work\BIT-102\harmony\BIT101-harmony\evidence\g07-device-20261208'
$remote = '/data/app/el2/100/base/cn.bit101.next/preferences/bit101_prefs'
& $HDC file recv $remote (Join-Path $dir 'bit101_prefs.g05r') 2>&1
"PREFS_EXIT=$LASTEXITCODE"
'DONE'
