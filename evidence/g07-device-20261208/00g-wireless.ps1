$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
'=== PC IPv4 ==='
Get-NetIPAddress -AddressFamily IPv4 2>$null | Where-Object { $_.IPAddress -notmatch '^127\.' } | Select-Object IPAddress, InterfaceAlias | Format-Table -AutoSize | Out-String
'=== ping last-known device IPs ==='
foreach ($ip in @('10.194.108.196','10.195.150.0','10.195.131.67','192.168.78.147')) {
  $r = & ping -n 1 -w 1000 $ip 2>&1 | Out-String
  $ok = $r -imatch 'TTL|ttl'
  "$ip reachable=$ok"
}
'=== try tconn wireless known endpoints ==='
foreach ($k in @('10.194.108.196:43669','10.195.150.0:43669','10.195.131.67:43669','192.168.78.147:43669')) {
  $r = & $HDC tconn $k 2>&1 | Out-String
  "$k => $($r.Trim())"
}
Start-Sleep -Seconds 1
'=== list targets ==='
& $HDC list targets -v 2>&1 | Out-String
'DONE'
