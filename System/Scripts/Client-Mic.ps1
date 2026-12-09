# Client-Mic.ps1 - CLIENT PC: WO Mic Client (phone microphone, driven by the shop agent) and VB-CABLE (virtual audio cable).
# Each one is installed silently ONLY when this PC does not have it yet (an image saved with them = nothing to do, seconds).
#   WO Mic  : Tools\WOMic\WOMicClientSetup*.exe /S  = program + desktop icon + driver (driver signed by Microsoft), no autostart,
#             no reboot. Goes to Program Files (x86)\WOMic; the agent finds it through its Windows "Installed apps" entry.
#   VB-CABLE: Tools\VBCABLE\ = the whole unzipped VB-CABLE pack (the setup needs the .inf/.sys/.cat next to it); setup -i -h.
#             Its driver is signed by its author, not by Microsoft: his certificate goes into this PC's Trusted Publishers
#             first - the same as ticking "Always trust software from Vincent Burel" when installing by hand. Without it
#             Windows asks, and a silent install as SYSTEM cannot answer.
#   A new audio device can become Windows' default: if the default speaker / microphone turned into a CABLE device, the
#   one from before is put back (customers' headphones keep their sound).
# Called by Client-Install step 1f (at boot as SYSTEM, or in image mode by the admin). Never on the master.
# Setting: ClientMicDrivers=off skips it. Exit 0 = both there, 1 = something did not install (see the lines above it).
# 20 Nov 2026 (owner: "the sound / mic drivers cannot be installed on some Windows"): the clients boot one of two images -
# Windows 10 IoT LTSC 2021 (19045) or Windows 11 Pro (26300, KORI06/11/23/25 seen). On Windows 11 boots VB-CABLE's setup said
# exit 0 but made no device. Now a WO Mic / VB-CABLE device without a working driver no longer counts as installed, and when
# VB-CABLE's setup leaves no working device its driver is installed directly (devcon, VB-Audio's Microsoft-signed Windows 10+
# package in Tools\VBCABLE). Only these two (our menu system's mic / sound drivers) - nothing else on the PC is touched.
#   -CheckOnly: only shows what it would do. On the master only with $env:OSYNC_MIC_TEST=1 (tests).
# 20 Nov 2026 (KORI06, Windows 11): at this point of the boot Windows 11 shows NO speaker / mic of the PC yet, so the new
# CABLE device became the default speaker (customers would hear nothing once their headphones appear). When the default speaker
# or mic is a CABLE device (or none) at the end, a copy of this script stays in the background (-WatchDefaults, 20 min) and,
# as soon as a real speaker / mic of the PC shows up, puts the default back on it. Only away from OUR CABLE device - another
# program's device is never chosen, a default the customer picked that is not CABLE is never changed.
#   -WatchDefaults [-WatchMinutes 20]: that background part only. Log C:\Users\Public\OSYNC-AudioDefaults.log
# 20 Nov 2026 (evening, from the boot reports' WO Mic block): the setup installs WO Mic's Microsoft-signed driver 2.1.0.0, but
# its device needs some seconds to start; the script installed the driver again at once from Tools\WOMic\driver, which held the
# setup's OLD 2017 driver (signed only by its maker) - ~15 PCs got that old womic.sys plus a second broken WO Mic device, and
# step 1f said FAIL on 10 Windows 10 PCs. Now: wait up to 45 s for the setup's device; the direct install (rarely needed) uses
# only the Microsoft-signed 2.1.0.0 package, pinned by SHA256 (Test-WoMicPackage), with the setup's hardware ID Root\WOMic.
param([switch]$CheckOnly, [switch]$WatchDefaults, [int]$WatchMinutes = 20)
. (Join-Path $PSScriptRoot 'Common.ps1')
# x64 program? (PE machine 0x8664)
function Test-X64Exe([string]$p) { try { $b = [IO.File]::ReadAllBytes($p); $pe = [BitConverter]::ToInt32($b, 0x3C); [BitConverter]::ToUInt16($b, $pe + 4) -eq 0x8664 } catch { $false } }
if ((Test-IsMaster) -and -not ($CheckOnly -and $env:OSYNC_MIC_TEST)) { Write-Host 'this is the master - nothing installed here'; exit 0 }
$osBuild = [int]"0$((Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction SilentlyContinue).CurrentBuildNumber)"
$WoMicDir = Join-Path $ToolsDir 'WOMic'
$VbDir = Join-Path $ToolsDir 'VBCABLE'
$failed = $false

function Get-MediaDevice([string]$Pattern) {
  # any class: Windows can list the VB-CABLE device with an EMPTY class and name (only HardwareID VBAudioVACWDM - seen on the
  # master 2026-11-17), so -Class MEDIA missed it; speakers / mics (AudioEndpoint, "CABLE Input (VB-Audio ...)") count too
  @(Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue | Where-Object { "$($_.FriendlyName)" -match $Pattern -or (@($_.HardwareID) -match $Pattern) })
}
# 21 Nov 2026: every caller wraps the result in @( ): with ONE device the function returns a single CIM object, whose .Count is
# EMPTY in Windows PowerShell 5.1 - a working WO Mic (one MEDIA device, no endpoint yet) counted as missing and step 1f said
# FAIL on 8-9 Windows 10 PCs (the report beside it showed ROOT\MEDIA\0001 WO Mic Device status OK)
# 20 Nov 2026: only a device that WORKS counts - Windows can keep a root device with no driver (empty class and name, only the
# HardwareID; the master has one for VB-CABLE since May), which looked "already on this PC" and was never repaired
function Get-WorkingDevice([string]$Pattern) {
  @(Get-MediaDevice $Pattern | Where-Object { "$($_.Status)" -eq 'OK' -and @('MEDIA', 'AudioEndpoint') -contains "$($_.Class)" })
}
# 20 Nov 2026 evening: at boot the image's own WO Mic device can need well over a minute to start. Wait for it: returns the
# working device(s) and the seconds waited. Show-WoMicState prints every WO Mic device with its status and problem code.
function Wait-WoMic([int]$Seconds) {
  $w = 0; $d = @(Get-WorkingDevice '(?i)WOMic|WO Mic')
  while (-not $d.Count -and $w -lt $Seconds) { Start-Sleep -Seconds 3; $w += 3; $d = @(Get-WorkingDevice '(?i)WOMic|WO Mic' )}
  [pscustomobject]@{ Dev = $d; Waited = $w }
}
function Show-WoMicState {
  foreach ($x in @(Get-MediaDevice '(?i)WOMic|WO Mic')) {
    $pc = (Get-PnpDeviceProperty -InstanceId $x.InstanceId -KeyName 'DEVPKEY_Device_ProblemCode' -ErrorAction SilentlyContinue).Data
    Write-Host "  $($x.InstanceId) | $($x.FriendlyName) | status $($x.Status) | class $($x.Class) | problem $pc"
  }
}
function Find-WoMicClient {
  $c = @()
  foreach ($k in 'HKLM:\SOFTWARE\WOW6432Node\Wolicheng\WOMic', 'HKLM:\SOFTWARE\Wolicheng\WOMic') {
    $d = (Get-ItemProperty -LiteralPath $k -ErrorAction SilentlyContinue).Install_Dir
    if ($d) { $c += (Join-Path $d 'WOMicClient.exe') }
  }
  $keys = 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
  foreach ($a in @(Get-ItemProperty $keys -ErrorAction SilentlyContinue | Where-Object { "$($_.DisplayName)" -like 'WO Mic*' })) {
    if ($a.DisplayIcon) { $c += ("$($a.DisplayIcon)" -replace '^"([^"]+)".*$', '$1' -replace ',\d+$', '').Trim() }
  }
  foreach ($pf in @(${env:ProgramFiles(x86)}, $env:ProgramFiles)) { if ($pf) { $c += (Join-Path $pf 'WOMic\WOMicClient.exe'); $c += (Join-Path $pf 'WO Mic\WOMicClient.exe') } }
  $c | Where-Object { $_ -and $_ -match '\.exe$' -and (Test-Path -LiteralPath $_) } | Select-Object -First 1
}
# runs a setup hidden; stops it (and what it started) when it is still busy after $Seconds - a setup waiting on a window
# nobody can see (SYSTEM at boot) must not hold up the rest of the boot setup
function Invoke-Setup([string]$Exe, [string]$Arguments, [int]$Seconds = 180) {
  $p = Start-Process -FilePath $Exe -ArgumentList $Arguments -WorkingDirectory (Split-Path -Parent $Exe) -WindowStyle Hidden -PassThru
  $null = $p.Handle
  if (-not $p.WaitForExit($Seconds * 1000)) {
    & (Join-Path $env:SystemRoot 'System32\taskkill.exe') /T /F /PID $p.Id 2>$null | Out-Null
    return "still running after $Seconds s - stopped"
  }
  "exit $($p.ExitCode)"
}

# ---------- default speaker / microphone (Windows Core Audio; IPolicyConfig = what the Sound panel uses) ----------
$audioOk = $false
try {
  if (-not ('OsyncAudio.Defaults' -as [type])) {
    Add-Type -ErrorAction Stop -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace OsyncAudio {
  [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class MMDeviceEnumerator { }
  [ComImport, Guid("870af99c-171d-4f9e-af0d-e63df40c2bc9")] class PolicyConfigClient { }
  [Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IMMDeviceEnumerator {
    [PreserveSig] int EnumAudioEndpoints(int dataFlow, int stateMask, out IntPtr devices);
    [PreserveSig] int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice device);
  }
  [Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IMMDevice {
    [PreserveSig] int Activate(ref Guid iid, int clsCtx, IntPtr activationParams, out IntPtr iface);
    [PreserveSig] int OpenPropertyStore(int access, out IntPtr store);
    [PreserveSig] int GetId([MarshalAs(UnmanagedType.LPWStr)] out string id);
  }
  [Guid("f8679f50-850a-41cf-9c72-430f290290c8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IPolicyConfig {
    [PreserveSig] int GetMixFormat([MarshalAs(UnmanagedType.LPWStr)] string id, IntPtr format);
    [PreserveSig] int GetDeviceFormat([MarshalAs(UnmanagedType.LPWStr)] string id, int isDefault, IntPtr format);
    [PreserveSig] int ResetDeviceFormat([MarshalAs(UnmanagedType.LPWStr)] string id);
    [PreserveSig] int SetDeviceFormat([MarshalAs(UnmanagedType.LPWStr)] string id, IntPtr endpointFormat, IntPtr mixFormat);
    [PreserveSig] int GetProcessingPeriod([MarshalAs(UnmanagedType.LPWStr)] string id, int isDefault, IntPtr defaultPeriod, IntPtr minPeriod);
    [PreserveSig] int SetProcessingPeriod([MarshalAs(UnmanagedType.LPWStr)] string id, IntPtr period);
    [PreserveSig] int GetShareMode([MarshalAs(UnmanagedType.LPWStr)] string id, IntPtr mode);
    [PreserveSig] int SetShareMode([MarshalAs(UnmanagedType.LPWStr)] string id, IntPtr mode);
    [PreserveSig] int GetPropertyValue([MarshalAs(UnmanagedType.LPWStr)] string id, IntPtr key, IntPtr value);
    [PreserveSig] int SetPropertyValue([MarshalAs(UnmanagedType.LPWStr)] string id, IntPtr key, IntPtr value);
    [PreserveSig] int SetDefaultEndpoint([MarshalAs(UnmanagedType.LPWStr)] string id, int role);
    [PreserveSig] int SetEndpointVisibility([MarshalAs(UnmanagedType.LPWStr)] string id, int visible);
  }
  public static class Defaults {
    // flow 0 = speakers (render), 1 = microphones (capture); role 0 console, 1 multimedia, 2 communications
    public static string Get(int flow, int role) {
      IMMDeviceEnumerator e = (IMMDeviceEnumerator)(new MMDeviceEnumerator());
      IMMDevice d;
      if (e.GetDefaultAudioEndpoint(flow, role, out d) != 0 || d == null) return "";
      string id;
      if (d.GetId(out id) != 0) return "";
      return id ?? "";
    }
    public static int Set(string id) {
      IPolicyConfig p = (IPolicyConfig)(new PolicyConfigClient());
      int hr = 0;
      for (int r = 0; r < 3; r++) { int h = p.SetDefaultEndpoint(id, r); if (h != 0) hr = h; }
      return hr;
    }
    // "Enable" in the Sound panel (a disabled speaker / mic) = endpoint visibility 1
    public static int Enable(string id) {
      IPolicyConfig p = (IPolicyConfig)(new PolicyConfigClient());
      return p.SetEndpointVisibility(id, 1);
    }
  }
}
'@
  }
  $audioOk = $true
} catch { Write-Host "  (default speaker / mic check not available: $($_.Exception.Message))" }
function Get-EndpointName([string]$Id) {
  if (-not $Id) { return '(none)' }
  $d = Get-PnpDevice -InstanceId ('SWD\MMDEVAPI\' + $Id) -ErrorAction SilentlyContinue
  if ($d -and $d.FriendlyName) { "$($d.FriendlyName)" } else { $Id }
}
function Get-AudioDefaults {
  if (-not $audioOk) { return $null }
  $r = @{}
  foreach ($f in 0, 1) { foreach ($role in 0, 1, 2) { $r["$f/$role"] = [OsyncAudio.Defaults]::Get($f, $role) } }
  $r
}
function Show-AudioDefaults([string]$When) {
  if (-not $audioOk) { return }
  Write-Host ("  default speaker {0}: {1}  |  default mic: {2}" -f $When, (Get-EndpointName ([OsyncAudio.Defaults]::Get(0, 0))), (Get-EndpointName ([OsyncAudio.Defaults]::Get(1, 0))))
}
$oursCable = '(?i)CABLE|VB-Audio'                                                                    # our VB-CABLE endpoints
$notReal   = '(?i)CABLE|VB-Audio|WO Mic|Parsec|Steam Streaming|Virtual|Sunshine|Zako|Remote Audio|Voicemeeter|Broadcast'
# the PC's own active speaker (flow 0) / mic (flow 1): not ours, not another program's virtual device
function Get-RealEndpoint([int]$Flow) {
  $pre = 'SWD\MMDEVAPI\{0.0.' + $Flow + '.*'
  Get-PnpDevice -Class AudioEndpoint -PresentOnly -ErrorAction SilentlyContinue |
    Where-Object { "$($_.Status)" -eq 'OK' -and "$($_.InstanceId)" -like $pre -and "$($_.FriendlyName)" -notmatch $notReal } | Select-Object -First 1
}
if ($WatchDefaults) {
  if (-not $audioOk) { exit 0 }
  $wlog = Join-Path $env:PUBLIC 'OSYNC-AudioDefaults.log'
  function WLog([string]$s) { try { [IO.File]::AppendAllText($wlog, ('{0} {1}{2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $s, "`r`n")) } catch { } }
  WLog "watching the default speaker / mic for $WatchMinutes min (away from VB-CABLE once the PC's own device shows up)"
  $end = (Get-Date).AddMinutes($WatchMinutes)
  $done = @{ 0 = $false; 1 = $false }
  while ((Get-Date) -lt $end -and -not ($done[0] -and $done[1])) {
    foreach ($f in 0, 1) {
      if ($done[$f]) { continue }
      $what = if ($f) { 'mic' } else { 'speaker' }
      $cur = [OsyncAudio.Defaults]::Get($f, 0)
      $curName = Get-EndpointName $cur
      if ($cur -and $curName -notmatch $oursCable) { $done[$f] = $true; WLog "default $what is $curName - left as it is"; continue }
      $real = Get-RealEndpoint $f
      if ($real -and $CheckOnly) { WLog "default $what is $curName - WOULD set it to the PC's $($real.FriendlyName) (check only)"; $done[$f] = $true }
      elseif ($real) {
        $hr = [OsyncAudio.Defaults]::Set($real.InstanceId.Substring(13))
        WLog ("default {0} was {1} - set to the PC's {2} (0x{3:X8})" -f $what, $curName, $real.FriendlyName, $hr)
        $done[$f] = $true
      }
    }
    if (-not ($done[0] -and $done[1])) { Start-Sleep -Seconds 15 }
  }
  WLog "done (speaker $(if ($done[0]) { 'ok' } else { 'no real one appeared' }), mic $(if ($done[1]) { 'ok' } else { 'no real one appeared' }))"
  exit 0
}
# devcon.exe for installing a driver straight from its .inf (WO Mic / VB-CABLE fallback)
# 18 Nov 2026: the devcon in WO Mic's own package is ARM64 only ("not a valid application for this OS platform" on every
# x64 client) - then OSLink's x64 devcon is used (game disk, signed by its maker, the same one Client-OslinkDrivers uses)
# 19 Nov 2026: "UnknownError" = its root (DigiCert Trusted Root G4) is not on this PC yet - accepted when the file is
# exactly OSLink 1.3.29.5's devcon.exe (SHA256 pinned, read on the master), as in Client-OslinkDrivers.ps1
function Get-Devcon {
  $own = Join-Path $WoMicDir 'driver\devcon.exe'
  if ((Test-Path -LiteralPath $own) -and (Test-X64Exe $own)) { return $own }
  $dcHash = 'A0E6271C610F096959D047D985DC69BC8819BBF26FB4CBD12CD776A24E625FA6'
  @(foreach ($d in (Get-SharedDrives).ToCharArray()) { "${d}:\LDPlayer\OSLink\bin\devcon.exe" }) | Where-Object { (Test-Path -LiteralPath $_) -and (Test-X64Exe $_) -and $(
    $sg = Get-AuthenticodeSignature -LiteralPath $_
    ($sg.Status -eq 'Valid' -and "$($sg.SignerCertificate.Subject)" -match 'Shanghai Chang Zhi') -or ((Get-FileHash -LiteralPath $_ -Algorithm SHA256).Hash -eq $dcHash)) } | Select-Object -First 1
}
# WO Mic's x64 driver for the direct install (Tools\WOMic\driver): 2.1.0.0 out of WOMicClientSetup6.4.exe, signed by Microsoft
# (Windows Hardware Compatibility Publisher) - the same driver the setup installs. 20 Nov 2026: it replaced the setup's 2017
# driver (signed only by its maker). The three files are pinned (SHA256, read on the master): nothing else is installed from here.
function Test-WoMicPackage {
  $want = [ordered]@{
    'womic.inf' = '8F2F3339A3CFD98742295B9C5864CE40922C1F6C783AAF70CE31A8DEFC720764'
    'womic.sys' = '75F080F206FF0C13701FF66388C4A404529D9EC71B2BA0F1FADD4B71481C0475'
    'womic.cat' = '24AE3420B9EF53B55B6D5DA957B11FDD526D35C28033FC967EA27155B374D200'
  }
  foreach ($n in $want.Keys) {
    $p = Join-Path $WoMicDir "driver\$n"
    if (-not (Test-Path -LiteralPath $p)) { return $false }
    if ((Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash -ne $want[$n]) { return $false }
  }
  $true
}
# devcon exit codes: 0 done, 1 done but Windows wants a restart, 2 failed
function Format-DevconExit([string]$r) { switch ($r) { 'exit 0' { 'exit 0 (done)' } 'exit 1' { 'exit 1 (done, Windows wants a restart - the device can work already)' } 'exit 2' { 'exit 2 (FAILED)' } default { $r } } }

# Owner, 20 Nov 2026: only the sound / mic drivers of OUR menu system (WO Mic, VB-CABLE) are handled here - never the PC's
# own sound card, Windows' sound services or any other program's audio device. The line below only READS what Windows shows
# (for the report), it changes nothing.
function Show-Sound([string]$When) {
  $ep = @(Get-PnpDevice -Class AudioEndpoint -PresentOnly -ErrorAction SilentlyContinue)
  Write-Host ("  speakers / mics {0} (Windows build {1}): {2}" -f $When, $osBuild, $(if ($ep) { ($ep | ForEach-Object { "$($_.FriendlyName) [$($_.Status)]" }) -join ', ' } else { 'none' }))
}
Show-Sound 'before'

# ---------- speakers / mics of OUR devices in Windows' list (MMDevices) ----------
# MMDevices registry: DeviceState 1 active, 2 disabled (switched off in the Sound panel), 4 not present, 8 unplugged
function Get-OurEndpoints([string]$AdapterPattern) {
  foreach ($flow in 'Render', 'Capture') {
    foreach ($k in @(Get-ChildItem "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\MMDevices\Audio\$flow" -ErrorAction SilentlyContinue)) {
      $p = Get-ItemProperty -LiteralPath (Join-Path $k.PSPath 'Properties') -ErrorAction SilentlyContinue
      $adapter = "$($p.'{b3f8fa53-0004-438e-9003-51a46e139bfc},6')"
      if ($adapter -notmatch $AdapterPattern) { continue }
      $st = [int64]"0$((Get-ItemProperty -LiteralPath $k.PSPath -ErrorAction SilentlyContinue).DeviceState)" -band 0xF
      [pscustomobject]@{ Flow = $flow; Name = "$($p.'{a45c254e-df1c-4efd-8020-67d146a850e0},2')"; Adapter = $adapter; State = $st
        Id = '{0.0.' + $(if ($flow -eq 'Render') { '0' } else { '1' }) + '.00000000}.' + $k.PSChildName.ToLowerInvariant() }
    }
  }
}
function Format-EpState([int]$s) { switch ($s) { 1 { 'active' } 2 { 'DISABLED' } 4 { 'not present' } 8 { 'unplugged' } default { "state $s" } } }

# 21 Nov 2026: VB-CABLE first, WO Mic after it. Sunshine's mic for remote players (0JayMic) writes into VB-CABLE, and the logs
# of KORI10/19/21/22 showed it failing ("0JayMic adapter unavailable") for 1.5-3.5 min after boot while this step was still busy
# with WO Mic (its setup and waits). WO Mic is the phone-mic button of our menu; Sunshine does not need it.
# ---------- VB-CABLE ----------
$vbPattern = '(?i)VBAudioVACWDM|VB-Audio Virtual Cable'
$vbDev = @(Get-WorkingDevice $vbPattern)
# VB-Audio's Windows 10+ driver package (signed by Microsoft) for the direct install; older Windows: the Windows 7 one
$vbInf = Join-Path $VbDir $(if ($osBuild -ge 16299) { 'vbMmeCable64_win10.inf' } else { 'vbMmeCable64_win7.inf' })
# root device(s) with VB-CABLE's HardwareID but no working driver (the setup / an old install left them)
function Get-VbBroken { @(Get-MediaDevice '(?i)VBAudioVACWDM' | Where-Object { "$($_.InstanceId)" -like 'ROOT\*' -and -not ("$($_.Status)" -eq 'OK' -and "$($_.Class)" -eq 'MEDIA') }) }
# Windows may switch the default to the new CABLE device a moment after it appears: watch ~20 s, put the old one back
function Restore-AudioDefaults($before) {
  for ($i = 0; $i -lt 10; $i++) {
    Start-Sleep -Seconds 2
    if (-not $before) { return }
    foreach ($f in 0, 1) {
      $old = $before["$f/0"]
      if (-not $old -or (Get-EndpointName $old) -match '(?i)CABLE') { continue }
      $now = @(0, 1, 2 | ForEach-Object { [OsyncAudio.Defaults]::Get($f, $_) })
      if (@($now | Where-Object { $_ -and $_ -ne $old -and (Get-EndpointName $_) -match '(?i)CABLE' }).Count) {
        $hr = [OsyncAudio.Defaults]::Set($old)
        Write-Host ("  default {0} had become a CABLE device - put back to {1} (0x{2:X8})" -f $(if ($f) { 'mic' } else { 'speaker' }), (Get-EndpointName $old), $hr)
      }
    }
  }
}
if ($vbDev.Count) {
  Write-Host "VB-CABLE: already on this PC ($($vbDev[0].FriendlyName))"
} else {
  $vbBroken = @(Get-VbBroken)
  if ($vbBroken) { Write-Host "VB-CABLE: device without a working driver: $(($vbBroken | ForEach-Object { "$($_.InstanceId) [$($_.Status), class '$($_.Class)']" }) -join ', ')" }
  $setup = Join-Path $VbDir $(if ([Environment]::Is64BitOperatingSystem) { 'VBCABLE_Setup_x64.exe' } else { 'VBCABLE_Setup.exe' })
  $cat = Join-Path $VbDir $(if ([Environment]::Is64BitOperatingSystem) { 'vbaudio_cable64_win7.cat' } else { 'vbaudio_cable_win7.cat' })
  if (-not (Test-Path -LiteralPath $setup) -or -not (Test-Path -LiteralPath $cat)) {
    Write-Host "VB-CABLE: missing on this PC, and no complete VB-CABLE pack in $VbDir - skipped"
  } elseif ($CheckOnly) {
    Write-Host "VB-CABLE: missing on this PC - would $(if ($osBuild -ge 22000 -and (Get-Devcon) -and (Test-Path -LiteralPath $vbInf)) { 'skip the setup (Windows 11) and run' } else { "install $(Split-Path -Leaf $setup); if that makes no working device:" }) devcon $(if (Get-VbBroken) { 'update' } else { 'install' }) $(Split-Path -Leaf $vbInf) VBAudioVACWDM (devcon: $(if (Get-Devcon) { Get-Devcon } else { 'NONE FOUND' }); Windows build $osBuild)"
  } else {
    # only the author's own signed files: the setup and the driver catalog must both be validly signed by him
    $sigCat = Get-AuthenticodeSignature -LiteralPath $cat
    $sigExe = Get-AuthenticodeSignature -LiteralPath $setup
    # VB-Audio signs as "Vincent Burel" (driver catalogs) and, since pack 45, "BUREL VINCENT Entrepreneur individuel" (setup)
    $okSig = { param($s) $s.Status -eq 'Valid' -and $s.SignerCertificate -and $s.SignerCertificate.Subject -match '(^|, )CN="?(Vincent Burel|BUREL VINCENT Entrepreneur individuel)"?(,|$)' }
    if (-not (& $okSig $sigCat) -or -not (& $okSig $sigExe)) {
      Write-Host "VB-CABLE: NOT installed - the files in $VbDir are not validly signed by VB-Audio (Vincent Burel): catalog $($sigCat.Status) $($sigCat.SignerCertificate.Subject -replace ',.*$', ''), setup $($sigExe.Status) $($sigExe.SignerCertificate.Subject -replace ',.*$', '')"
      $failed = $true
    } else {
      Write-Host "VB-CABLE: missing - installing it silently"
      $cert = $sigCat.SignerCertificate
      $st = New-Object Security.Cryptography.X509Certificates.X509Store('TrustedPublisher', 'LocalMachine')
      $st.Open('ReadWrite')
      if (@($st.Certificates | Where-Object { $_.Thumbprint -eq $cert.Thumbprint }).Count) { Write-Host "  publisher already trusted ($($cert.Thumbprint))" }
      else { $st.Add($cert); Write-Host "  publisher 'Vincent Burel' added to Trusted Publishers ($($cert.Thumbprint))" }
      $st.Close()
      $before = Get-AudioDefaults
      Show-AudioDefaults 'before'
      # 21 Nov 2026: on Windows 11 the setup has never made a working device (it says exit 0, every boot) - go straight to the
      # direct install below instead of waiting for it first (Sunshine's remote mic waits for VB-CABLE)
      $skipSetup = $osBuild -ge 22000 -and (Get-Devcon) -and (Test-Path -LiteralPath $vbInf)
      if ($skipSetup) { $r = 'skipped'; Write-Host "  Windows 11 (build $osBuild): the setup is skipped - it makes no working VB-CABLE on Windows 11" }
      else { $r = Invoke-Setup $setup '-i -h'; Restore-AudioDefaults $before }
      $vbDev = @(Get-WorkingDevice $vbPattern)
      # 20 Nov 2026: on the Windows 11 image the setup says exit 0 and makes nothing - then the driver goes in directly, the way
      # Windows' own device installer does it (devcon = SetupAPI): a new root device "VBAudioVACWDM", or the driverless one updated
      if (-not $vbDev.Count) {
        $dc = Get-Devcon
        if ($dc -and (Test-Path -LiteralPath $vbInf)) {
          $verb = if (Get-VbBroken) { 'update' } else { 'install' }
          Write-Host "  $(if ($skipSetup) { 'installing' } else { "the setup ($r) made no working VB-CABLE - installing" }) the driver directly: devcon $verb $(Split-Path -Leaf $vbInf) VBAudioVACWDM"
          $dcRes = Invoke-Setup $dc ($verb + ' "' + $vbInf + '" VBAudioVACWDM') 90
          Write-Host "  devcon: $(Format-DevconExit $dcRes)"
          Restore-AudioDefaults $before
          $vbDev = @(Get-WorkingDevice $vbPattern)
          $r = "setup $r, devcon $verb $dcRes"
        } else { Write-Host "  the setup ($r) made no working VB-CABLE, and no devcon / $(Split-Path -Leaf $vbInf) for a direct install" }
      }
      if ($vbDev.Count) { Write-Host "VB-CABLE: installed ($r) -> $($vbDev[0].FriendlyName)" }
      else {
        $left = @(Get-VbBroken)
        Write-Host "VB-CABLE: NOT installed ($r)$(if ($left) { ' - device without driver: ' + (($left | ForEach-Object { "$($_.InstanceId) $($_.Status)" }) -join ', ') })"
        $failed = $true
      }
      Show-AudioDefaults 'after'
    }
  }
}
# ---------- VB-CABLE's speaker / mic switched off in the Sound panel ----------
# 20 Nov 2026 (owner: "Sunshine does not find VB-CABLE"): Sunshine 0JAYSHOP's mic for remote players (0JayMic, mic_backend auto /
# vb_cable) writes the customer's voice into an ACTIVE speaker whose adapter is "VB-Audio Virtual Cable", and the game hears it
# on "CABLE Output". A VB-CABLE speaker / mic that was disabled (in the image; several PCs show one renamed "NOT USE") is not
# seen at all - so they are enabled here again, names kept. Only VB-CABLE's own endpoints; nothing else is touched.
# (Get-OurEndpoints / Format-EpState above)
function Get-VbEndpoints { Get-OurEndpoints '(?i)VB-Audio' }
$vbEps = @(Get-VbEndpoints | Where-Object { $_.State -ne 4 })
if ($vbEps) {
  Write-Host "  VB-CABLE speakers / mics: $(($vbEps | ForEach-Object { "$($_.Flow) '$($_.Name)' $(Format-EpState $_.State)" }) -join ', ')"
  foreach ($e in @($vbEps | Where-Object { $_.State -eq 2 })) {
    if ($CheckOnly -or -not $audioOk) { Write-Host "  would enable VB-CABLE $($e.Flow) '$($e.Name)' (Sunshine's mic needs it)"; continue }
    $hr = try { [OsyncAudio.Defaults]::Enable($e.Id) } catch { -1 }
    Start-Sleep -Milliseconds 500
    $now = @(Get-VbEndpoints | Where-Object { $_.Id -eq $e.Id } | Select-Object -First 1)
    Write-Host ("  enabled VB-CABLE {0} '{1}' (Sunshine's mic needs it): 0x{2:X8} -> {3}" -f $e.Flow, $e.Name, $hr, $(if ($now) { Format-EpState $now[0].State } else { '?' }))
  }
  if (-not @($vbEps | Where-Object { $_.Flow -eq 'Render' -and $_.State -ne 4 }).Count) { Write-Host '  VB-CABLE has no speaker side on this PC - Sunshine cannot pass the remote player''s mic' }
}

# ---------- WO Mic ----------
$wmExe = Find-WoMicClient
$wmDev = @(Get-WorkingDevice '(?i)WOMic|WO Mic')
# 20 Nov 2026 evening (9 Windows 10 PCs "mic problem" in the console): the image has WO Mic (program + device ROOT\MEDIA\0001
# with the Microsoft-signed womic.sys), but at step 1f the device had not started yet. The setup ran again, 45 s, devcon update,
# 3 s, still not started -> FAIL; the report a few minutes later showed the same device OK. So: program here and its device
# present = wait for that device first (up to 120 s); nothing is installed when it starts.
if ($wmExe -and -not $wmDev.Count -and @(Get-MediaDevice '(?i)WOMic|WO Mic').Count -and -not $CheckOnly) {
  Write-Host 'WO Mic: program here and its device present, not started yet - waiting for it (up to 120 s)'
  Show-WoMicState
  $ww = Wait-WoMic 120; $wmDev = $ww.Dev
  Write-Host "  after $($ww.Waited) s: $(if ($wmDev.Count) { 'working' } else { 'still not working' })"
}
if ($wmExe -and $wmDev.Count) {
  Write-Host "WO Mic: already on this PC ($wmExe; device: $($wmDev[0].FriendlyName))"
} else {
  $setup = Get-ChildItem -LiteralPath $WoMicDir -Filter 'WOMicClientSetup*.exe' -File -ErrorAction SilentlyContinue | Sort-Object Name -Descending | Select-Object -First 1
  if (-not $setup) {
    Write-Host "WO Mic: missing on this PC, and no installer in $WoMicDir - skipped"
  } elseif ($CheckOnly) {
    Write-Host "WO Mic: missing on this PC (program: $(if ($wmExe) { 'yes' } else { 'no' }), device: $(if ($wmDev.Count) { 'yes' } else { 'no' })) - would install $($setup.Name)"
    Write-Host "  direct-install driver (only if the setup's device does not work after 45 s): $(if (Test-WoMicPackage) { 'Microsoft-signed 2.1.0.0 OK' } else { 'NOT the pinned Microsoft-signed package - would not install' }); devcon: $(if (Get-Devcon) { Get-Devcon } else { 'NONE FOUND' })"
  } else {
    Write-Host "WO Mic: missing (program: $(if ($wmExe) { 'yes' } else { 'no' }), device: $(if ($wmDev.Count) { 'yes' } else { 'no' })) - installing $($setup.Name) silently"
    Show-AudioDefaults 'before'
    # Trust WO Mic's maker (Beijing Wolicheng) as before - the same as ticking "Always trust" by hand: without it the silent setup
    # was seen waiting on a question nobody sees (2026-11-17, KORI12). 20 Nov 2026: on Windows 10 / 11 the setup installs its
    # Microsoft-signed driver; the maker's certificate now comes from driver\wolicheng-publisher.cer (thumbprint pinned), because
    # womic.cat is the Microsoft-signed one now (see Test-WoMicPackage).
    $wmDrv = Join-Path $WoMicDir 'driver'
    $wmCer = Join-Path $wmDrv 'wolicheng-publisher.cer'
    $wmThumb = 'DBFE96736ED5A71652ED4F6A2554B9135DA246DE'
    if (Test-Path -LiteralPath $wmCer) {
      $wmCert = $null
      try { $wmCert = New-Object Security.Cryptography.X509Certificates.X509Certificate2($wmCer) } catch { }
      if ($wmCert -and $wmCert.Thumbprint -eq $wmThumb) {
        $st = New-Object Security.Cryptography.X509Certificates.X509Store('TrustedPublisher', 'LocalMachine')
        $st.Open('ReadWrite')
        if (@($st.Certificates | Where-Object { $_.Thumbprint -eq $wmThumb }).Count) { Write-Host "  publisher already trusted ($wmThumb)" }
        else { $st.Add($wmCert); Write-Host "  publisher 'Beijing Wolicheng' added to Trusted Publishers ($wmThumb)" }
        $st.Close()
      } else { Write-Host "  $wmCer is not Wolicheng's certificate $wmThumb - publisher not trusted" }
    }
    $r = Invoke-Setup $setup.FullName '/S'
    $wmExe = Find-WoMicClient
    # 20 Nov 2026: the setup's own WO Mic device needs some seconds to start - wait for it (up to 45 s) before installing anything.
    # Before, the driver was installed again at once from an OLD package (2017, signed only by its maker): that put the old
    # womic.sys under the setup's running device, left a second broken WO Mic device (problem 14) and made step 1f say FAIL on
    # 10 Windows 10 PCs although their WO Mic worked a minute later.
    $wmDev = @(Get-WorkingDevice '(?i)WOMic|WO Mic')
    $waited = 0
    while (-not $wmDev.Count -and $waited -lt 45) { Start-Sleep -Seconds 3; $waited += 3; $wmDev = @(Get-WorkingDevice '(?i)WOMic|WO Mic' )}
    if ($waited) { Write-Host "  waited $waited s for the setup's WO Mic device: $(if ($wmDev.Count) { 'working' } else { 'still not working' })" }
    if (-not $wmDev.Count) {
      $dc = Get-Devcon
      $wmInf = Join-Path $wmDrv 'womic.inf'
      if (-not (Test-WoMicPackage)) { Write-Host "  no direct install: $wmDrv does not hold WO Mic's Microsoft-signed x64 driver 2.1.0.0" }
      elseif (-not $dc) { Write-Host '  no direct install: no x64 devcon.exe found' }
      else {
        if ($dc -ne (Join-Path $wmDrv 'devcon.exe')) { Write-Host "  WO Mic's own devcon is not x64 - using $dc" }
        # a WO Mic device that is there but not working gets the driver again (update); none at all = a new root device (install)
        $verb = if (@(Get-MediaDevice '(?i)WOMic|WO Mic').Count) { 'update' } else { 'install' }
        Write-Host "  device still missing - installing the Microsoft-signed driver directly: devcon $verb womic.inf Root\WOMic"
        # 19 Nov 2026: built outside the "..." - the nested quotes inside $( ) split it, and 'Seconds' got the .inf path (FAIL on 8 PCs)
        $dcArgs = $verb + ' "' + $wmInf + '" Root\WOMic'
        $dcRes = Invoke-Setup $dc $dcArgs 90
        Write-Host "  devcon: $(Format-DevconExit $dcRes)"
        # the device restarts after the driver install: give it time like the setup's (was 3 s, too short at boot)
        $ww = Wait-WoMic 60; $wmDev = $ww.Dev
        Write-Host "  after devcon: $(if ($wmDev.Count) { "working after $($ww.Waited) s" } else { "still not working after $($ww.Waited) s" })"
      }
    }
    if ($wmExe -and $wmDev.Count) { Write-Host "WO Mic: installed ($r) -> $wmExe; device: $($wmDev[0].FriendlyName)" }
    else { Write-Host "WO Mic: NOT installed ($r; program: $(if ($wmExe) { $wmExe } else { 'missing' }), device: $(if ($wmDev.Count) { 'yes' } else { 'missing' }))"; Show-WoMicState; $failed = $true }
    Show-AudioDefaults 'after'
  }
}

# ---------- WO Mic's microphone: the one programs see ----------
# 21 Nov 2026 (owner: "some Windows block our microphone driver"): on the 7 PCs of one Windows 10 image (KORI01/02/04/05/09/14/23)
# the WO Mic device and its driver (WOVAD) work, but "Microphone (WO Mic Device)" - what Sunshine, games, Discord and the phone
# mic button use - is not in Windows' list (boot reports: SWD\MMDEVAPI\...{214C6F77-...} status Unknown, present False); the
# other images have it. Step 1f said OK because only the device was looked at. Now the microphone itself is checked, and when
# it is not active: 1 switched off in the Sound panel -> enabled  2 still not -> the WO Mic device is restarted (Windows builds
# its microphone again)  3 still not -> WO Mic's Microsoft-signed driver is put on the device again (devcon update). Only WO
# Mic's own device and microphone. Windows' microphone privacy switch is only REPORTED: it is for every microphone of the PC.
function Get-WoMicEndpoint { @(Get-OurEndpoints '(?i)WO ?Mic' | Where-Object { $_.Flow -eq 'Capture' }) }
function Test-WoMicEndpoint {
  if (@(Get-WoMicEndpoint | Where-Object { $_.State -eq 1 }).Count) { return $true }
  @(Get-PnpDevice -Class AudioEndpoint -PresentOnly -ErrorAction SilentlyContinue | Where-Object { "$($_.FriendlyName)" -match '(?i)WO ?Mic' -and "$($_.Status)" -eq 'OK' }).Count -gt 0
}
function Wait-WoMicEndpoint([int]$Seconds) { $w = 0; while (-not (Test-WoMicEndpoint) -and $w -lt $Seconds) { Start-Sleep -Seconds 2; $w += 2 }; Test-WoMicEndpoint }
function Show-WoMicEndpoint([string]$When) {
  $eps = @(Get-WoMicEndpoint)
  Write-Host "  WO Mic microphone $When`: $(if ($eps) { ($eps | ForEach-Object { "'$($_.Name)' $(Format-EpState $_.State)" }) -join ', ' } else { "none in Windows' list" })"
}
$wmMedia = @(Get-MediaDevice '(?i)WOMic|WO Mic' | Where-Object { "$($_.Class)" -eq 'MEDIA' -and "$($_.Status)" -eq 'OK' })
if ($wmMedia.Count) {
  # a WO Mic device that has just started (the setup above, or a slow boot) builds its microphone a few seconds later
  if (Wait-WoMicEndpoint 20) { Show-WoMicEndpoint 'ok' }
  else {
    Show-WoMicEndpoint 'NOT ACTIVE (programs cannot use it)'
    if ($CheckOnly -or -not $audioOk) { Write-Host '  would: enable it / restart the WO Mic device / put its Microsoft-signed driver on again' }
    else {
      $ok = $false
      foreach ($e in @(Get-WoMicEndpoint | Where-Object { $_.State -eq 2 })) {
        $hr = try { [OsyncAudio.Defaults]::Enable($e.Id) } catch { -1 }
        Write-Host ("  1 enabled WO Mic microphone '{0}' (switched off in the Sound panel): 0x{1:X8}" -f $e.Name, $hr)
      }
      $ok = Wait-WoMicEndpoint 6
      if (-not $ok) {
        foreach ($d in $wmMedia) {
          try {
            Disable-PnpDevice -InstanceId $d.InstanceId -Confirm:$false -ErrorAction Stop; Start-Sleep -Seconds 2
            Enable-PnpDevice -InstanceId $d.InstanceId -Confirm:$false -ErrorAction Stop
            Write-Host "  2 restarted the WO Mic device $($d.InstanceId) (Windows builds its microphone again)"
          } catch { Write-Host "  2 could not restart $($d.InstanceId): $($_.Exception.Message)" }
        }
        $ok = Wait-WoMicEndpoint 30
      }
      if (-not $ok) {
        $dc = Get-Devcon; $wmInf = Join-Path (Join-Path $WoMicDir 'driver') 'womic.inf'
        if ($dc -and (Test-WoMicPackage)) {
          $dcRes = Invoke-Setup $dc ('update "' + $wmInf + '" Root\WOMic') 90
          Write-Host "  3 WO Mic's Microsoft-signed driver put on again: devcon update womic.inf Root\WOMic - $(Format-DevconExit $dcRes)"
          $ok = Wait-WoMicEndpoint 60
        } else { Write-Host "  3 no driver re-install: $(if (-not $dc) { 'no x64 devcon.exe' } else { 'Tools\WOMic\driver is not the pinned Microsoft-signed package' })" }
      }
      Show-WoMicEndpoint 'after'
      if ($ok) { Write-Host '  WO Mic microphone: working now' }
      else {
        $drv = $wmMedia | ForEach-Object { "$($_.InstanceId) driver $((Get-PnpDeviceProperty -InstanceId $_.InstanceId -KeyName 'DEVPKEY_Device_DriverVersion' -ErrorAction SilentlyContinue).Data) $((Get-PnpDeviceProperty -InstanceId $_.InstanceId -KeyName 'DEVPKEY_Device_DriverInfPath' -ErrorAction SilentlyContinue).Data)" }
        Write-Host "  WO Mic microphone: STILL NOT in Windows' list ($($drv -join '; ')) - the phone mic / Sunshine cannot use WO Mic on this PC"
        $failed = $true
      }
    }
  }
}
# Windows' microphone privacy switch (for EVERY microphone of the PC - reported, never changed here)
$micConsent = "$((Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\microphone' -ErrorAction SilentlyContinue).Value)"
$micPolicy = "$((Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy' -ErrorAction SilentlyContinue).LetAppsAccessMicrophone)"
if ($micConsent -eq 'Deny' -or $micPolicy -eq '2') { Write-Host "  NOTE: Windows' microphone privacy switch is OFF on this PC (ConsentStore '$micConsent', policy LetAppsAccessMicrophone '$micPolicy') - programs get no sound from ANY mic; not changed here (Settings > Privacy > Microphone)" }

# default speaker / mic is our CABLE device (or there is none yet - Windows 11 at this point of the boot): watch in the
# background and give it back to the PC's own device when that shows up
if (-not $CheckOnly -and $audioOk) {
  $dSpk = Get-EndpointName ([OsyncAudio.Defaults]::Get(0, 0)); $dMic = Get-EndpointName ([OsyncAudio.Defaults]::Get(1, 0))
  if ($dSpk -match "$oursCable|^\(none\)$" -or $dMic -match "$oursCable|^\(none\)$") {
    Start-Process -FilePath powershell.exe -WindowStyle Hidden -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"", '-WatchDefaults', '-WatchMinutes', '20')
    Write-Host "  default speaker $dSpk / mic $dMic - watching 20 min in the background: back to the PC's own device when it shows up (C:\Users\Public\OSYNC-AudioDefaults.log)"
  }
}
if ($failed) { exit 1 }
exit 0
