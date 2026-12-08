$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
foreach ($p in @('COM3','COM4')) {
  "=== -t $p shell echo OK ==="
  & $HDC -t $p shell echo HelloFrom_$p 2>&1 | Out-String
  "=== -t $p bm dump version (applicationInfo) ==="
  $d = & $HDC -t $p shell bm dump -n cn.bit101.next 2>&1 | Out-String
  $d -split "`n" | Where-Object { $_ -match 'versionCode|versionName|applicationInfo' } | ForEach-Object { $_.Trim() } | Select-Object -First 8
}
'DONE'
