# Client-EA.ps1 - register the shared EA app (Launchers\EA) on a client. Client-Install.ps1 runs it.
# Diskless: run as administrator in super-workstation (image edit) mode so it stays in the image.
# Re-running it after the move to the new layout repoints the registry, service and shortcuts to the new place.
#   Client-EA.ps1              install (registry, EABackgroundService, protocols, shortcuts)
#   Client-EA.ps1 -Autostart   also start EA silently at logon
#   Client-EA.ps1 -Uninstall   remove what this script added
#   Client-EA.ps1 -DryRun      show only
param([switch]$Autostart, [switch]$Uninstall, [switch]$DryRun)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Common.ps1')
$setupDir = Join-Path $DataDir 'EA'                                        # ea-client.reg, ea-games.reg, InstallData\
$eaRoot   = Get-LauncherDir 'EA'
$exeDir   = Join-Path $eaRoot 'EA Desktop'
$svcExe   = Join-Path $exeDir 'EABackgroundService.exe'
$launcher = Join-Path $exeDir 'EALauncher.exe'
$regFile  = Join-Path $setupDir 'ea-client.reg'
$svcPath  = '"' + $svcExe + '" -start'
$lnks     = @('C:\ProgramData\Microsoft\Windows\Start Menu\Programs\EA\EA.lnk')   # 17 Nov: no desktop icon (owner: only the game menu there)
function Say($m) { Write-Host $m }

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $DryRun -and -not $isAdmin) { throw 'Run as administrator.' }
$svc = Get-CimInstance Win32_Service -Filter "Name='EABackgroundService'"

if ($Uninstall) {
    Say 'Uninstall shared EA registration'
    if ($DryRun) { Say "  would remove service, HKLM EA keys pointing to $eaRoot, shortcuts, autostart"; return }
    if ($svc) {
        if ($svc.PathName -notlike "*$eaRoot*") { Say "  service points elsewhere ($($svc.PathName)) - left alone" }
        else { Stop-Service EABackgroundService -Force -ErrorAction SilentlyContinue; Invoke-CimMethod -InputObject $svc -MethodName Delete | Out-Null; Say '  service removed' }
    }
    foreach ($k in 'HKLM:\SOFTWARE\Electronic Arts\EA Desktop', 'HKLM:\SOFTWARE\WOW6432Node\Electronic Arts\EA Desktop') {
        if ((Test-Path $k) -and ((Get-ItemProperty $k).ClientPath -like "$eaRoot*")) { Remove-Item $k -Recurse -Force; Say "  removed $k" }
    }
    Remove-ItemProperty 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run' -Name EADM -ErrorAction SilentlyContinue
    foreach ($l in $lnks) { if (Test-Path $l) { Remove-Item $l -Force; Say "  removed $l" } }
    return
}

# 9 Dec 2026: 'EA Desktop' is a symbolic link that the EA app's launcher deletes and makes again every
# time it starts (master: link written 18:39:18, EADesktop.exe started 18:39:20). A client that logs on
# while this step runs saw the folder empty for a moment: 5 boots on KORI04/18/21 ended "missing: ...".
# Wait up to 30 s for the link to come back before giving up.
for ($i = 0; $i -lt 10 -and -not ((Test-Path -LiteralPath $svcExe) -and (Test-Path -LiteralPath $launcher)); $i++) {
    if ($i -eq 0) { Say "EA app files not there yet ($exeDir is being remade by the EA launcher?) - waiting up to 30 s" }
    Start-Sleep -Seconds 3
}

foreach ($f in $svcExe, $launcher, $regFile) { if (-not (Test-Path -LiteralPath $f)) { throw "missing: $f  (EA app must be in Launchers\EA on the master, then OSYNC.bat > 1 Update clients)" } }
Say "EA app: $exeDir"
if ($svc) { Say "existing service: $($svc.PathName)" } else { Say 'service: will be created' }
if ($DryRun) { Say "would import $regFile, set service -> $svcPath, shortcuts, autostart=$Autostart"; return }

# 1) registry: install paths + origin/origin2/link2ea/ealink protocols
# reg.exe prints its success message on stderr, which Windows PowerShell 5.1 turns into a
# terminating error under -ErrorAction Stop; run it as a process and check the exit code instead.
$p = Start-Process -FilePath reg.exe -ArgumentList ('import "' + $regFile + '"') -Wait -PassThru -WindowStyle Hidden
# 21 Nov 2026: once more after 10 s (a client that booted while the master rewrote the file read half of it)
if ($p.ExitCode -ne 0) { Say "reg import failed ($($p.ExitCode)) - trying again in 10 s"; Start-Sleep -Seconds 10; $p = Start-Process -FilePath reg.exe -ArgumentList ('import "' + $regFile + '"') -Wait -PassThru -WindowStyle Hidden }
if ($p.ExitCode -ne 0) { throw "reg import failed ($($p.ExitCode))" }
Say 'registry imported'

# 1b) EA-app games on the shared disks: install-check keys, uninstall keys and EA install records
$gamesReg = Join-Path $setupDir 'ea-games.reg'
if (Test-Path -LiteralPath $gamesReg) {
    $p = Start-Process -FilePath reg.exe -ArgumentList ('import "' + $gamesReg + '"') -Wait -PassThru -WindowStyle Hidden
    if ($p.ExitCode -ne 0) { Say "WARNING game registry import failed ($($p.ExitCode))" } else { Say 'game registry imported' }
}
$srcData = Join-Path $setupDir 'InstallData'
if (Test-Path -LiteralPath $srcData) {
    $dstData = Join-Path $env:ProgramData 'EA Desktop\InstallData'
    New-Item -ItemType Directory -Force -Path $dstData | Out-Null
    & robocopy.exe $srcData $dstData /E /R:1 /W:1 /NP /NFL /NDL /NJH /NJS | Out-Null
    Say ("EA install records copied: " + ((Get-ChildItem $srcData -Directory | ForEach-Object Name) -join ', '))
}

# 2) background service (needed to install/launch EA games)
if ($svc) {
    if ($svc.State -ne 'Stopped') { Stop-Service EABackgroundService -Force }
    $r = Invoke-CimMethod -InputObject $svc -MethodName Change -Arguments @{ PathName = $svcPath }
    if ($r.ReturnValue -ne 0) { throw "service change failed ($($r.ReturnValue))" }
} else {
    New-Service -Name EABackgroundService -BinaryPathName $svcPath -DisplayName 'EABackgroundService' -StartupType Manual | Out-Null
}
Say "service -> $svcPath"

# 3) shortcuts
$sh = New-Object -ComObject WScript.Shell
foreach ($l in $lnks) {
    New-Item -ItemType Directory -Force -Path (Split-Path $l) | Out-Null
    $s = $sh.CreateShortcut($l); $s.TargetPath = $launcher; $s.WorkingDirectory = $exeDir; $s.IconLocation = "$launcher,0"; $s.Save()
}
Say 'shortcuts created'

# 4) optional silent start at logon (all users)
#    an autostart made before (e.g. pointing at the old layout) is kept but repointed here
$hadAutostart = [bool](Get-ItemProperty 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run' -ErrorAction SilentlyContinue).EADM
if ($Autostart -or $hadAutostart) {
    Set-ItemProperty 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run' -Name EADM -Value ('"' + $launcher + '" -silentOs')
    Say 'autostart: EA starts silently at logon'
}

# 5) EA AntiCheat (Apex / Battlefield cannot start without it on this PC)
& (Join-Path $PSScriptRoot 'Client-EA-AntiCheat.ps1')

# 6) check (9 Dec 2026: 37 of ~1040 boots on 7 PCs since 4 Dec ended "FAIL (exit 1)" here - "Cannot start service
#    EABackgroundService" while the EA app, started at logon, was starting or stopping the same service. The service is
#    Manual and the EA app starts it itself, so a busy service is waited for and retried, and a last refusal is only reported)
for ($i = 1; $i -le 4; $i++) {
    $s = Get-Service EABackgroundService -ErrorAction SilentlyContinue
    if (-not $s -or $s.Status -eq 'Running') { break }
    if ("$($s.Status)" -like '*Pending') { Start-Sleep -Seconds 3; continue }
    try { Start-Service EABackgroundService -ErrorAction Stop; break }
    catch { if ($i -eq 4) { Say "EABackgroundService did not start now ($($_.Exception.Message.Trim())) - the EA app starts it when it opens" } else { Start-Sleep -Seconds 3 } }
}
Start-Sleep -Seconds 2
$svc = Get-CimInstance Win32_Service -Filter "Name='EABackgroundService'"
Say ("EABackgroundService: {0}  {1}" -f $svc.State, $svc.PathName)
Say ("registry ClientPath: " + (Get-ItemProperty 'HKLM:\SOFTWARE\Electronic Arts\EA Desktop').ClientPath)
Say 'Done.'
