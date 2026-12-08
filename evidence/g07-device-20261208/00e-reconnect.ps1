$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
'=== USB devices (pnputil, filtered) ==='
$pn = & pnputil /enum-devices /connected 2>&1 | Out-String
$pn -split "`n" | Where-Object { $_ -imatch 'HDC|Huawei|Harmony|MIA|ADB|Android|USB\\|Serial|Composite' } | ForEach-Object { $_.TrimEnd() }
'=== Win32_SerialPort / PnP via CIM ==='
Get-CimInstance Win32_PnPEntity 2>$null | Where-Object { $_.Name -imatch 'HDC|Huawei|Harmony|MIA|Android|serial|USB' } | Select-Object -First 30 Name, Status | Format-Table -AutoSize | Out-String
'=== try tconn COM3,COM4 with baud ==='
foreach ($k in @('COM3,921600','COM4,921600')) {
  "--- tconn $k ---"
  & $HDC tconn $k 2>&1 | Out-String
}
Start-Sleep -Seconds 1
'=== list targets after tconn ==='
& $HDC list targets -v 2>&1 | Out-String
'DONE'
