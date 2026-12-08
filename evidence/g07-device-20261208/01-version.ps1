$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
'=== target ==='
& $HDC list targets 2>&1 | Out-String
'=== bm dump applicationInfo (read the applicationInfo block, not appQuickFix versionCode=0) ==='
$dump = & $HDC shell bm dump -n cn.bit101.next 2>&1 | Out-String
$lines = $dump -split "`n"
for ($i=0; $i -lt $lines.Count; $i++) {
  if ($lines[$i] -match 'applicationInfo') {
    "--- applicationInfo context ---"
    $lines[$i..([Math]::Min($i+40,$lines.Count-1))] | Where-Object { $_ -match 'versionCode|versionName|applicationInfo|name' } | ForEach-Object { $_.Trim() }
  }
}
'=== all versionCode/versionName lines with context ==='
$lines | Where-Object { $_ -match 'versionCode|versionName' } | ForEach-Object { $_.Trim() }
'=== VER_DONE ==='
