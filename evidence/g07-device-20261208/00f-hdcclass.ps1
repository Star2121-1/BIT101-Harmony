$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
'=== pnputil class HDC full ==='
& pnputil /enum-devices /class HDC 2>&1 | Out-String
'=== all connected USB VID/PID ==='
$pn = & pnputil /enum-devices /connected 2>&1 | Out-String
$pn -split "`n" | Where-Object { $_ -imatch 'USB\\VID' } | ForEach-Object { $_.Trim() }
'=== hdc reconnect ==='
& $HDC reconnect 2>&1 | Out-String
Start-Sleep -Seconds 2
'=== list targets -v ==='
& $HDC list targets -v 2>&1 | Out-String
'=== other hdc binaries ==='
Get-ChildItem -Path 'F:\Agent_Work\BIT-102' -Recurse -Filter 'hdc.exe' -ErrorAction SilentlyContinue | Select-Object -First 10 FullName | Format-Table -AutoSize | Out-String
'DONE'
