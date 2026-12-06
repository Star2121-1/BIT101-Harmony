$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
$dir = 'F:\Agent_Work\BIT-102\harmony\BIT101-harmony\evidence\map-click-recheck-20261207'

'=== STEP 0: version ==='
$ver = & $HDC shell bm dump -n cn.bit101.next 2>&1 | Out-String
($ver -split "`n" | Where-Object { $_ -match 'versionCode|versionName' } | Select-Object -First 4)

'=== STEP 1: start app ==='
& $HDC shell aa start -a EntryAbility -b cn.bit101.next 2>&1 | Out-String
Start-Sleep -Seconds 3

'=== STEP 2: dump layout ==='
$cmd = & $HDC shell uitest dumpLayout 2>&1 | Out-String
"DUMP_CMD=$cmd"
if ($cmd -match 'saved to:(\S+)') {
  $remote = $Matches[1].Trim()
  "REMOTE=$remote"
  & $HDC file recv $remote (Join-Path $dir '00-front.json') 2>&1 | Out-String
}

'=== STEP 3: focused ability ==='
$af = & $HDC shell aa dump 2>&1 | Out-String
($af -split "`n" | Where-Object { $_ -match 'bundleName|focused' } | Select-Object -First 8)
