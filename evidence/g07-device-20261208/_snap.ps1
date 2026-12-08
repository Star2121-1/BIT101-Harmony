param(
  [string]$Name = 'snap',
  [switch]$Fresh,
  [switch]$Shot
)
$HDC = 'F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe'
$dir = 'F:\Agent_Work\BIT-102\harmony\BIT101-harmony\evidence\g07-device-20261208'
if ($Fresh) {
  & $HDC shell aa force-stop cn.bit101.next 2>&1 | Out-Null
  Start-Sleep -Seconds 2
  & $HDC shell aa start -a EntryAbility -b cn.bit101.next 2>&1 | Out-Null
  Start-Sleep -Seconds 5
}
$c = & $HDC shell uitest dumpLayout 2>&1 | Out-String
if ($c -match 'saved to:(\S+)') {
  $remote = $Matches[1].Trim()
  & $HDC file recv $remote (Join-Path $dir ($Name + '.json')) 2>&1 | Out-Null
  "SNAP $Name OK remote=$remote"
} else {
  "SNAP $Name FAIL out=$c"
}
if ($Shot) {
  $png = '/data/local/tmp/g07-' + $Name + '.png'
  & $HDC shell uitest screenCap -p $png 2>&1 | Out-Null
  & $HDC file recv $png (Join-Path $dir ($Name + '.png')) 2>&1 | Out-Null
  "SHOT $Name OK"
}
'DONE'
