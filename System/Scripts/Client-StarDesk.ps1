# Client-StarDesk.ps1 - CLIENT PC: StarDesk (remote desktop for games, GearUP Portal Pte. Ltd.) - 28 Nov 2026, the owner:
# "add this program to the game menu and open it as soon as a client boots" (https://www.stardesk.net).
#   Installed silently ONLY when this PC does not have it yet (an image saved with it = nothing to do, a second):
#   Tools\StarDesk\StarDesk-Setup.exe /S /D=<Program Files>\StarDesk  (NSIS; the official setup, see OSYNC-SOURCE.txt).
#   The setup brings StarDesk's own drivers (all signed by Microsoft, so no question is asked): virtual display (IDD),
#   virtual audio, virtual input, ViGEmBus 1.21.442 and USB-over-IP - this script lists the devices before and after, so the
#   boot report shows what the setup changed next to Sunshine / Zako / VB-CABLE.
#   Nobody is signed in: the customer / the shop signs in in StarDesk itself (a normal LW boot forgets it at the next restart).
#   Only a setup validly signed by GearUP Portal Pte. Ltd. is run. A StarDesk window the setup opens as SYSTEM (invisible,
#   session 0) is closed again; the customer's copy is started at logon by System\Client\StarDesk.vbs /boot (task
#   OSYNC-StarDeskStart, Client-Install step 1x).
# Called by Client-Install step 1x (at boot as SYSTEM, or in image mode by the admin). Never on the master.
# Exit 0 = StarDesk is there (or nothing to do), 1 = it did not install.
param([switch]$CheckOnly)
. (Join-Path $PSScriptRoot 'Common.ps1')
if (Test-IsMaster) { Write-Host 'this is the master - nothing installed here'; exit 0 }
$Dir = Join-Path $ToolsDir 'StarDesk'
$pf = if ($env:ProgramW6432) { $env:ProgramW6432 } else { $env:ProgramFiles }
$InstallDir = Join-Path $pf 'StarDesk'

# where StarDesk.exe is on this PC: our place, then what the setup wrote under Uninstall
function Find-StarDesk {
  $c = @(Join-Path $InstallDir 'StarDesk.exe')
  foreach ($k in 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*') {
    foreach ($u in @(Get-ItemProperty -Path $k -ErrorAction SilentlyContinue | Where-Object { "$($_.DisplayName)" -match '(?i)^StarDesk' })) {
      if ($u.InstallLocation) { $c += Join-Path "$($u.InstallLocation)".Trim('"') 'StarDesk.exe' }
      if ($u.DisplayIcon) { $c += ("$($u.DisplayIcon)" -replace ',\d+$', '').Trim('"') }
    }
  }
  $c | Where-Object { $_ -match '(?i)StarDesk\.exe$' -and (Test-Path -LiteralPath $_) } | Select-Object -First 1
}
# StarDesk's own devices + every display / sound device, one line each (to compare before / after the setup)
function Get-Devices {
  @(Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue | Where-Object {
      $_.Class -in 'Display', 'Monitor', 'MEDIA' -or "$($_.FriendlyName)" -match '(?i)stardesk|sdidd|sdv|vigem|virtual gamepad|usbip|sdusb'
    } | ForEach-Object { '{0}: {1} ({2})' -f $_.Class, $_.FriendlyName, $_.Status } | Sort-Object -Unique)
}
function Get-State {
  $svc = @(Get-Service -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '(?i)stardesk' -or $_.DisplayName -match '(?i)stardesk' } |
    ForEach-Object { "$($_.Name) $($_.Status) ($($_.StartType))" })
  $exe = Find-StarDesk
  $run = @(foreach ($k in 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run') {
      $p = Get-ItemProperty -Path $k -ErrorAction SilentlyContinue
      if ($p) { $p.PSObject.Properties | Where-Object { $_.Name -notmatch '^PS' -and "$($_.Value)" -match '(?i)stardesk' } | ForEach-Object { "$($_.Name)=$($_.Value)" } }
    })
  $procs = @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '(?i)stardesk' } | ForEach-Object { "$($_.Name)[s$($_.SessionId)]" } | Sort-Object -Unique)
  'version {0}; services: {1}; startup entries: {2}; running: {3}' -f $(if ($exe) { (Get-Item -LiteralPath $exe).VersionInfo.FileVersion } else { '-' }),
    $(if ($svc.Count) { $svc -join ', ' } else { 'none' }), $(if ($run.Count) { $run -join ' | ' } else { 'none' }), $(if ($procs.Count) { $procs -join ', ' } else { 'none' })
}
function Save-ExePath([string]$exe) {
  $k = [Microsoft.Win32.RegistryKey]::OpenBaseKey('LocalMachine', 'Registry64').CreateSubKey('SOFTWARE\OSYNC\StarDesk')
  try { $k.SetValue('Exe', $exe) } finally { $k.Close() }    # StarDesk.vbs reads it
}

$exe = Find-StarDesk
if ($exe) {
  Save-ExePath $exe
  Write-Host "StarDesk: already on this PC ($exe; $(Get-State))"
  exit 0
}
# the newest setup in Tools\StarDesk (by its file version, then by date)
$setup = Get-ChildItem -LiteralPath $Dir -Filter 'StarDesk*.exe' -File -ErrorAction SilentlyContinue | Sort-Object `
  @{ Expression = { try { [version]($_.VersionInfo.FileVersion -replace '[^\d\.].*$', '') } catch { [version]'0.0' } }; Descending = $true },
  @{ Expression = { $_.LastWriteTime }; Descending = $true } | Select-Object -First 1
if (-not $setup) { Write-Host "StarDesk: missing on this PC, and no setup in $Dir - skipped"; exit 0 }
if ($CheckOnly) { Write-Host "StarDesk: missing on this PC - would install $($setup.Name) ($($setup.VersionInfo.FileVersion)) /S /D=$InstallDir"; exit 0 }

$sig = Get-AuthenticodeSignature -LiteralPath $setup.FullName
if ($sig.Status -ne 'Valid' -or -not $sig.SignerCertificate -or $sig.SignerCertificate.Subject -notmatch '(^|, )CN="?GearUP Portal Pte\. Ltd\."?(,|$)') {
  Write-Host "StarDesk: NOT installed - $($setup.Name) is not validly signed by GearUP Portal Pte. Ltd. (signature $($sig.Status): $(if ($sig.SignerCertificate) { $sig.SignerCertificate.Subject } else { 'none' }))"
  exit 1
}
$before = Get-Devices
Write-Host "StarDesk: missing - installing $($setup.Name) ($($setup.VersionInfo.FileVersion)) silently to $InstallDir"
# NSIS: /S = silent, /D= must be the last argument, unquoted (spaces allowed)
$r = Invoke-Installer $setup.FullName ('/S /D=' + $InstallDir) 'StarDesk setup' 300
# a StarDesk window the setup opened as SYSTEM is invisible (session 0) and would block the customer's own copy
foreach ($p in @(Get-Process -Name 'StarDesk' -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq 0 })) {
  try { Stop-Process -Id $p.Id -Force -ErrorAction Stop; Write-Host "  closed the StarDesk window the setup opened as SYSTEM (pid $($p.Id))" } catch {}
}
$after = Get-Devices
$added = @($after | Where-Object { $before -notcontains $_ })
$gone = @($before | Where-Object { $after -notcontains $_ })
Write-Host "  devices added by the setup: $(if ($added.Count) { $added -join ' | ' } else { 'none' })"
if ($gone.Count) { Write-Host "  devices gone / changed after the setup: $($gone -join ' | ')" }
$exe = Find-StarDesk
if ($exe) {
  Save-ExePath $exe
  Write-Host "StarDesk: installed (exit $($r.Code), $($r.Sec) s) -> $exe; $(Get-State)"
  exit 0
}
Write-Host "StarDesk: NOT installed (exit $($r.Code), $($r.Sec) s; no StarDesk.exe in $InstallDir)"
exit 1
