# Client-FiveMVoice.ps1 - CLIENT: FiveM voice chat ready from the start (21 Nov 2026, the owner: "microphone on, the right
# headset and microphone from the start, microphone volume at the top, push to talk").
# FiveM keeps GTA's voice settings in <profile>\AppData\Roaming\CitizenFX\fivem.cfg ("seta profile_voice... "), and it picks
# the devices by their NUMBER in Windows' DirectSound list (0 = the first device: on the shop's PCs "Steam Streaming Speakers"
# / "CABLE Output" - the wrong ones). A number that points at no device can crash FiveM's settings menu (FiveM's own source
# says so for profile_vidMonitor), so the numbers are worked out on this PC each time, never guessed:
#   speakers   = Windows' default playback device (during a stream Sunshine makes its own sink the default: it is right then too)
#   microphone = a customer streaming in (Sunshine's log: a stream started and not ended): the virtual microphone Sunshine
#                plays the customer's voice into ("Mic sink open: ..." in its log: Steam Streaming Microphone / VB-Audio
#                Virtual Cable -> CABLE Output / Parsec Virtual Audio; none named: Steam's, else CABLE Output, as Sunshine's
#                auto choice) - someone at the PC: Windows' default communications microphone (the headset)
# Also: voice chat on, microphone on, push to talk (GTA's key N), microphone volume 10 / 10, voice chat volume 10 / 10.
# FiveM itself takes the microphone level from Windows (and evens it out); the headset's Windows level is NOT touched
# (shop rule: only our WO Mic / VB-CABLE, never the PC's sound card).
#   -Launch    the current user, just before FiveM starts (Client-GameStart.ps1, card "fivem" in Settings\game-start.json)
#   -Boot      every user profile + Default (Client-GtaSettings.ps1, boot step 1h): the same, someone-at-the-PC devices
#   -Print     show the devices and what would be written, write nothing
# Settings ClientFiveMVoice = on (default) | off | PC names.
param([switch]$Launch, [switch]$Boot, [switch]$Print)
. (Join-Path $PSScriptRoot 'Common.ps1')
. (Join-Path $PSScriptRoot 'SunshineClient-Lib.ps1')
$ErrorActionPreference = 'Continue'
$log = Join-Path $env:PUBLIC 'OSYNC-FiveMVoice.log'
function Note([string]$s) { Write-Output $s; if (-not $Print) { try { [IO.File]::AppendAllText($log, ('{0} {1}{2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $s, "`r`n")) } catch { } } }

$on = (Get-Setting 'ClientFiveMVoice' 'on').Trim()
if (-not ($on -match '^(?i)(on|yes|1|true)$' -or (@($on -split '[,;\s]+') -contains $env:COMPUTERNAME))) { Note "FiveM voice: off (ClientFiveMVoice=$on)"; exit 0 }

# ---------- Windows' audio devices: the DirectSound list FiveM counts in, and the default devices ----------
if (-not ('OsyncAudio' -as [type])) {
  Add-Type -TypeDefinition @'
using System; using System.Collections.Generic; using System.Runtime.InteropServices;
public static class OsyncAudio {
  public delegate bool DSEnumCallback(IntPtr guid, [MarshalAs(UnmanagedType.LPWStr)] string desc, [MarshalAs(UnmanagedType.LPWStr)] string module, IntPtr ctx);
  [DllImport("dsound.dll")] static extern int DirectSoundEnumerateW(DSEnumCallback cb, IntPtr ctx);
  [DllImport("dsound.dll")] static extern int DirectSoundCaptureEnumerateW(DSEnumCallback cb, IntPtr ctx);
  // "guid|name" in DirectSound's order; the first one (no guid) is Windows' "Primary ... Driver"
  public static List<string> List(bool capture) {
    var l = new List<string>();
    DSEnumCallback cb = (g, d, m, c) => { string gs = g == IntPtr.Zero ? "" : ((Guid)Marshal.PtrToStructure(g, typeof(Guid))).ToString("B"); l.Add(gs + "|" + d); return true; };
    if (capture) DirectSoundCaptureEnumerateW(cb, IntPtr.Zero); else DirectSoundEnumerateW(cb, IntPtr.Zero);
    GC.KeepAlive(cb); return l;
  }
  [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class MMDeviceEnumeratorCom {}
  [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IMMDeviceEnumerator { [PreserveSig] int EnumAudioEndpoints(int dataFlow, int mask, out IntPtr devices); [PreserveSig] int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice ep); }
  [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IMMDevice { [PreserveSig] int Activate(ref Guid iid, int ctx, IntPtr p, out IntPtr o); [PreserveSig] int OpenPropertyStore(int access, out IntPtr store); [PreserveSig] int GetId([MarshalAs(UnmanagedType.LPWStr)] out string id); }
  // flow 0 = playback, 1 = recording; role 0 = console, 2 = communications. The id ends in the DirectSound guid.
  public static string DefaultId(int flow, int role) {
    try { var e = (IMMDeviceEnumerator)(new MMDeviceEnumeratorCom()); IMMDevice d; if (e.GetDefaultAudioEndpoint(flow, role, out d) != 0 || d == null) return ""; string id; d.GetId(out id); return id ?? ""; }
    catch { return ""; }
  }
}
'@
}
# FiveM's number = the place in DirectSound's list without its first, guid-less "Primary" entry (FiveM's MumbleVoice.cpp)
function Get-DsList([bool]$capture) { @([OsyncAudio]::List($capture) | ForEach-Object { $p = $_ -split '\|', 2; [pscustomobject]@{ Guid = $p[0].ToLower(); Name = $p[1] } } | Where-Object { $_.Guid }) }
function Find-ByGuid($list, [string]$endpointId) { if ($endpointId -match '\.(\{[0-9a-fA-F\-]+\})$') { $g = $Matches[1].ToLower(); for ($i = 0; $i -lt $list.Count; $i++) { if ($list[$i].Guid -eq $g) { return $i } } }; -1 }
function Find-ByName($list, [string]$needle) { for ($i = 0; $i -lt $list.Count; $i++) { if ($list[$i].Name -like "*$needle*") { return $i } }; -1 }

function Get-VoiceDevices([bool]$streamCheck) {
  $out = @(Get-DsList $false); $in = @(Get-DsList $true)   # @( ): ONE device comes back as one object without .Count (PS 5.1)
  $r = [ordered]@{ outIndex = -1; outName = ''; inIndex = -1; inName = ''; why = '' }
  $r.outIndex = Find-ByGuid $out ([OsyncAudio]::DefaultId(0, 0))
  if ($r.outIndex -lt 0) { $r.outIndex = Find-ByGuid $out ([OsyncAudio]::DefaultId(0, 2)) }
  $streaming = $false; $sinkName = ''
  if ($streamCheck) {
    $inst = Get-ActiveSunshine
    $streaming = Test-SunshineStreaming $inst
    if ($streaming) {
      $lines = @(ConvertFrom-Log (Read-LogBytes $inst.Log 0).Text)
      $ls = -1; for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i].Text -match $reStart) { $ls = $i } }
      foreach ($x in @($lines | Select-Object -Skip ([Math]::Max(0, $ls - 200)))) { if ($x.Text -match '^Mic sink open: (.+?) \[|^Mic sink open: (Parsec Virtual Audio)') { $sinkName = ($Matches[1] + $Matches[2]).Trim() } }
    }
  }
  if ($streaming) {
    # the capture side of the device Sunshine plays the customer's voice into
    $needles = switch -Regex ($sinkName) { 'Steam' { @('Steam Streaming Microphone') } 'VB-Audio|CABLE' { @('CABLE Output') } 'Parsec' { @('Parsec') } default { @('Steam Streaming Microphone', 'CABLE Output') } }
    foreach ($n in $needles) { $i = Find-ByName $in $n; if ($i -ge 0) { $r.inIndex = $i; break } }
    $r.why = "a customer is streaming in (Sunshine: $(if ($sinkName) { "mic sink $sinkName" } else { 'no mic sink line yet' }))"
  }
  if ($r.inIndex -lt 0) {
    $r.inIndex = Find-ByGuid $in ([OsyncAudio]::DefaultId(1, 2))
    if ($r.inIndex -lt 0) { $r.inIndex = Find-ByGuid $in ([OsyncAudio]::DefaultId(1, 0)) }
    if (-not $r.why) { $r.why = 'someone at the PC: Windows default devices' } elseif ($r.inIndex -ge 0) { $r.why += ' - its virtual microphone not found, Windows default microphone' }
  }
  if ($r.outIndex -ge 0) { $r.outName = $out[$r.outIndex].Name }
  if ($r.inIndex -ge 0) { $r.inName = $in[$r.inIndex].Name }
  $r.outCount = $out.Count; $r.inCount = $in.Count
  $r
}

# ---------- fivem.cfg ----------
# seta "profile_x" "v" lines: replaced when there, added when not; the rest of the file stays as FiveM wrote it
function Set-FiveMCfg([string]$file, $values) {
  $lines = New-Object System.Collections.Generic.List[string]
  if (Test-Path -LiteralPath $file) { foreach ($l in [IO.File]::ReadAllLines($file)) { $lines.Add($l) } }
  foreach ($k in $values.Keys) {
    $new = 'seta "{0}" "{1}"' -f $k, $values[$k]; $done = $false
    for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i] -match ('^\s*seta\s+"?' + [regex]::Escape($k) + '"?\s')) { $lines[$i] = $new; $done = $true } }
    if (-not $done) { $lines.Add($new) }
  }
  if ($Print) { Write-Output "  would write $file"; return }
  New-Item -ItemType Directory -Force -Path (Split-Path -Parent $file) | Out-Null
  $tmp = "$file.osync-new"
  [IO.File]::WriteAllText($tmp, (($lines -join "`n") + "`n"), (New-Object Text.UTF8Encoding $false))
  if (Test-Path -LiteralPath $file) { [IO.File]::Replace($tmp, $file, [NullString]::Value) } else { Move-Item -LiteralPath $tmp -Destination $file }
}
function Get-Values($dev) {
  $v = [ordered]@{
    'profile_voiceEnable' = 1; 'profile_voiceOutput' = 1; 'profile_voiceTalkEnabled' = 1
    'profile_voiceChatMode' = 1            # 1 = push to talk (FiveM: GetChatMode() == 1), key N
    'profile_voiceMicVolume' = 10; 'profile_voiceOutputVolume' = 10
  }
  if ($dev.outIndex -ge 0) { $v['profile_voiceOutputDevice'] = $dev.outIndex }
  if ($dev.inIndex -ge 0) { $v['profile_voiceInputDevice'] = $dev.inIndex }
  $v
}

$dev = Get-VoiceDevices ([bool]$Launch -or ($Print -and -not $Boot))
Note ("FiveM voice on {0}: {1} | speakers #{2} {3} | microphone #{4} {5} | DirectSound lists: {6} playback, {7} recording" -f $env:COMPUTERNAME, $dev.why, $dev.outIndex, $dev.outName, $dev.inIndex, $dev.inName, $dev.outCount, $dev.inCount)
if ($dev.outIndex -lt 0 -or $dev.inIndex -lt 0) { Note '  a device was not found - its number is left as it was (a wrong number can crash FiveM''s settings menu)' }
$vals = Get-Values $dev
if ($Boot) {
  # every profile on this PC + Default (new users get it too); the menu card sets it again for the user at FiveM's start
  $profiles = @(Get-ChildItem 'C:\Users' -Directory -Force -ErrorAction SilentlyContinue | Where-Object { $_.Name -notin 'Public', 'All Users', 'Default User' -and (Test-Path -LiteralPath (Join-Path $_.FullName 'AppData\Roaming') -ErrorAction SilentlyContinue) })
  foreach ($p in $profiles) { $f = Join-Path $p.FullName 'AppData\Roaming\CitizenFX\fivem.cfg'; try { Set-FiveMCfg $f $vals; if (-not $Print) { Note "  -> $f" } } catch { Note "  $f : $($_.Exception.Message)" } }
} else {
  $f = Join-Path $env:APPDATA 'CitizenFX\fivem.cfg'
  try { Set-FiveMCfg $f $vals; if (-not $Print) { Note "  -> $f" } } catch { Note "  $f : $($_.Exception.Message)" }
}
if ($Print) { $vals.GetEnumerator() | ForEach-Object { Write-Output ('  seta "{0}" "{1}"' -f $_.Key, $_.Value) } }
exit 0
