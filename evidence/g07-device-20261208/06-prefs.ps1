$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
'=== preferences dir ==='
& $HDC shell "ls -la /data/app/el2/100/base/cn.bit101.next/preferences/ 2>&1" 2>&1 | Out-String
'=== find preference xml/json files ==='
& $HDC shell "find /data/app/el2/100/base/cn.bit101.next/preferences/ -type f 2>/dev/null" 2>&1 | Out-String
'DONE'
