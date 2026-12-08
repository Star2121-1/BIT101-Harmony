$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
'=== hdc list targets ==='
& $HDC list targets 2>&1 | Out-String
'=== battery / connected ==='
& $HDC shell echo DEVICE_OK 2>&1 | Out-String
'=== bm dump applicationInfo versionCode/versionName ==='
$dump = & $HDC shell bm dump -n cn.bit101.next 2>&1 | Out-String
$dump -split "`n" | Where-Object { $_ -match 'versionCode|versionName|appQuickFix|applicationInfo' } | ForEach-Object { $_.Trim() }
'=== current focus ==='
& $HDC shell aa dump 2>&1 | Out-String | Select-String -Pattern 'focus|MISSION|cn.bit101.next' | Select-Object -First 20
'ENV_DONE'
