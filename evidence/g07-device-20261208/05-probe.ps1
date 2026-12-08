$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
'=== uiInput help ==='
& $HDC shell uitest uiInput 2>&1 | Out-String
'=== whoami / root? ==='
& $HDC shell id 2>&1 | Out-String
'=== find app prefs dir ==='
& $HDC shell "find /data/app -maxdepth 6 -type d -name '*cn.bit101*' 2>/dev/null" 2>&1 | Out-String
'=== try ls app base ==='
& $HDC shell "ls -la /data/app/el2/100/base/cn.bit101.next/ 2>&1" 2>&1 | Out-String
'DONE'
