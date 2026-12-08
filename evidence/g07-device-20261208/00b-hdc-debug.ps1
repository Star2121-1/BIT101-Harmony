$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
'=== hdc -v ==='
& $HDC -v 2>&1 | Out-String
'=== hdc kill ==='
& $HDC kill 2>&1 | Out-String
Start-Sleep -Seconds 1
'=== hdc start -r (server foreground) ==='
& $HDC start -r 2>&1 | Out-String
Start-Sleep -Seconds 2
'=== hdc list targets (after restart) ==='
& $HDC list targets 2>&1 | Out-String
'=== hdc list targets -v ==='
& $HDC list targets -v 2>&1 | Out-String
'=== env HDC_SERVER / connects ==='
Get-ChildItem Env: | Where-Object { $_.Name -match 'HDC|OHOS|DEVICE' } | ForEach-Object { $_.Name + '=' + $_.Value } | Out-String
'DONE'
