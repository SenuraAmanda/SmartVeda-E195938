param([string]$ProjectPath = 'C:\Projects\smartveda')
$ErrorActionPreference = 'Stop'
$p = Join-Path $ProjectPath 'android\app\src\main\AndroidManifest.xml'
$m = Get-Content -Raw -LiteralPath $p
if ($m -notmatch 'android\.permission\.INTERNET') {
  $m = [regex]::Replace($m,'(<manifest\b[^>]*>)',('$1' + "`r`n    <uses-permission android:name=`"android.permission.INTERNET`" />"),1)
  [IO.File]::WriteAllText($p,$m,(New-Object System.Text.UTF8Encoding($false)))
}
