# Master-Snapshot-EA.ps1 - MASTER (no admin needed; Master-Update.ps1 runs it). Exports the EA app registry
# (HKLM Electronic Arts keys + origin/origin2/link2ea/ealink protocols) into System\Data\EA\ea-client.reg,
# with every install path pointed at the shared copy in Launchers\EA. Client-EA.ps1 imports it.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Common.ps1')
$setupDir = Join-Path $DataDir 'EA'
New-Item -ItemType Directory -Force -Path $setupDir | Out-Null
$shared = Get-SharedDrives
$eaDir = Get-LauncherDir 'EA'
if (-not (Test-Path -LiteralPath (Join-Path $eaDir 'EA Desktop'))) { Write-Output "EA app not in Launchers ($eaDir) - nothing to do"; exit 0 }
$oldEsc = 'C:\\Program Files\\Electronic Arts\\EA Desktop'
$newEsc = $eaDir -replace '\\', '\\'
Write-Output "shared drives: $shared   EA app: $eaDir"
# 21 Nov 2026: a file is written only when its content changed. The watcher runs this every hour, and a client that booted
# while the file was being rewritten (KORI01 12:07:59, rewrite 12:08) read half a file: "reg import failed (1)", EA app FAIL.
function Write-IfChanged([string]$file, [string]$text) {
  if ((Test-Path -LiteralPath $file) -and [IO.File]::ReadAllText($file, [Text.Encoding]::Unicode) -ceq $text) { return $false }
  $tmpf = "$file.new"; [IO.File]::WriteAllText($tmpf, $text, [Text.Encoding]::Unicode)
  if (Test-Path -LiteralPath $file) { [IO.File]::Replace($tmpf, $file, [NullString]::Value) } else { Move-Item -LiteralPath $tmpf -Destination $file }
  $true
}$keys = 'HKLM\SOFTWARE\Electronic Arts', 'HKLM\SOFTWARE\WOW6432Node\Electronic Arts',
        'HKLM\SOFTWARE\Classes\origin', 'HKLM\SOFTWARE\Classes\origin2',
        'HKLM\SOFTWARE\Classes\link2ea', 'HKLM\SOFTWARE\Classes\ealink'
$tmp = Join-Path $env:TEMP ('ea_snap_' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp | Out-Null
$body = New-Object System.Text.StringBuilder
[void]$body.AppendLine('Windows Registry Editor Version 5.00')
$i = 0
foreach ($k in $keys) {
    $i++; $f = Join-Path $tmp "$i.reg"
    & reg.exe export $k $f /y 2>$null | Out-Null
    if (-not (Test-Path $f)) { Write-Warning "missing key: $k"; continue }
    $t = [IO.File]::ReadAllText($f)        # reg export writes UTF-16 LE
    $t = $t -replace '^\s*Windows Registry Editor Version 5\.00\s*', ''
    [void]$body.AppendLine(''); [void]$body.Append($t.Replace($oldEsc, $newEsc).Replace($oldEsc.ToLower(), $newEsc))
}
$out = Join-Path $setupDir 'ea-client.reg'
$chg = Write-IfChanged $out $body.ToString()
Get-ChildItem $tmp | ForEach-Object { $_.Delete() }; [IO.Directory]::Delete($tmp)
$left = (Select-String -Path $out -Pattern 'Program Files\\\\Electronic Arts' -SimpleMatch:$false | Measure-Object).Count
Write-Output "$(if ($chg) { 'written' } else { 'unchanged' }): $out  (lines still pointing at C:\Program Files\Electronic Arts: $left)"

# --- games installed through the EA app: their "Install Dir" keys (EA's install check), their
#     uninstall keys (by Product GUID) and EA's install records, for games on shared disks E-I
$gameKeys = @{}
foreach ($hive in 'HKLM:\SOFTWARE\WOW6432Node', 'HKLM:\SOFTWARE') {
    foreach ($pub in Get-ChildItem $hive -ErrorAction SilentlyContinue) {
        foreach ($k in Get-ChildItem $pub.PSPath -ErrorAction SilentlyContinue) {
            $p = Get-ItemProperty $k.PSPath -ErrorAction SilentlyContinue
            $d = $p.'Install Dir'
            if ($d -and $d -match ('^[' + $shared + ']:\\') -and (Test-Path -LiteralPath $d)) { $gameKeys[$k.Name] = $p.'Product GUID' }
        }
    }
}
$gb = New-Object System.Text.StringBuilder
[void]$gb.AppendLine('Windows Registry Editor Version 5.00')
$exportList = New-Object System.Collections.Generic.List[string]
foreach ($name in $gameKeys.Keys) {
    $exportList.Add($name)
    $guid = $gameKeys[$name]
    if ($guid) { foreach ($u in "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$guid", "HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\$guid") { if (Test-Path "Registry::$u") { $exportList.Add($u) } } }
}
$tmp2 = Join-Path $env:TEMP ('ea_games_' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp2 | Out-Null
$j = 0
foreach ($k in ($exportList | Sort-Object -Unique)) {
    $j++; $f = Join-Path $tmp2 "$j.reg"
    & reg.exe export $k $f /y 2>$null | Out-Null
    if (Test-Path $f) { [void]$gb.AppendLine(''); [void]$gb.Append(([IO.File]::ReadAllText($f) -replace '^\s*Windows Registry Editor Version 5\.00\s*', '')) }
}
Get-ChildItem $tmp2 | ForEach-Object { $_.Delete() }; [IO.Directory]::Delete($tmp2)
$gamesReg = Join-Path $setupDir 'ea-games.reg'
[void](Write-IfChanged $gamesReg $gb.ToString())
$installData = Join-Path $env:ProgramData 'EA Desktop\InstallData'
if (Test-Path $installData) { & robocopy.exe $installData (Join-Path $setupDir 'InstallData') /MIR /R:1 /W:1 /NP /NFL /NDL /NJH /NJS | Out-Null }
Write-Output ("EA games for clients: " + (($gameKeys.Keys | ForEach-Object { ($_ -split '\\')[-1] + ' -> ' + (Get-ItemProperty "Registry::$_").'Install Dir' }) -join '; '))
Write-Output "written: $gamesReg  + InstallData ($((Get-ChildItem (Join-Path $setupDir 'InstallData') -Directory -ErrorAction SilentlyContinue | ForEach-Object Name) -join ', '))"
