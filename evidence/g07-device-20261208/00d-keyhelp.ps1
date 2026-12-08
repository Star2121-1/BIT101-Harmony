$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
'=== hdc help (connect related) ==='
$h = & $HDC help 2>&1 | Out-String
$h -split "`n" | Where-Object { $_ -imatch 'key|connect|tconn|target|list|auth' } | ForEach-Object { $_.TrimEnd() }
'=== hdc list targets retries ==='
for ($i=1; $i -le 5; $i++) {
  $r = & $HDC list targets 2>&1 | Out-String
  "retry$i : $($r.Trim())"
  Start-Sleep -Milliseconds 800
}
'=== hdc list targets -v full ==='
& $HDC list targets -v 2>&1 | Out-String
'DONE'
