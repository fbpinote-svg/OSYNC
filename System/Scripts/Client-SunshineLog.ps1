# Client-SunshineLog.ps1 - CLIENT: what Sunshine did when customers streamed in (21 Nov 2026, the owner: "which screens can they
# reach, are there errors - collect everything first, no fixes yet", including the drivers). READ ONLY: nothing is changed.
# Works with the shop's Sunshine (Tools\Sunshine0J) and with a Sunshine of the PC's own (C:\Program Files\Sunshine ...):
# the one that runs is followed. Reports go to the master's report service (Master-ClientReports.ps1), its own route
# http://<MasterIP>:4670/sunshine-report -> C:\ProgramData\OSYNC\ClientReports\Sunshine\<ip>-<time>.txt there, phases:
#   sunshine-boot     4 min after boot: which Sunshine, its settings, the screens / GPUs / virtual displays now, drivers
#   sunshine-session  2 min after a stream started: app, display used, requested size / fps, capture size, encoder, VDD, errors
#   sunshine-end      when the stream ended (Sunshine's own end lines): the whole stream's log + the drivers after it
#   sunshine-error    errors / fatal lines outside a stream (start-up, VDD, encoder probing) - at most 5 per boot
#   sunshine-stopped  the Sunshine process went away (crash / service restart) - at most 3 per boot
# Every report: one "SESSION n=..." line per stream and one "OUTSIDE" line for the lines outside streams (key=value, read by
# Tool-SunshineLogs.ps1 on the master), the errors, the log lines, the display / audio / input devices with problem codes and
# drivers, Windows' System log (display, GPU, PnP, virtual drivers), setupapi device installs.
#   -Watch [-Minutes 1440]   follow the log (Client-Install starts it at boot, Settings ClientSunshineLog=on)
#   -Report [-Phase name]    one report now           -Print   show it here instead of sending it
#   -LogFile <sunshine.log>  read that log (e.g. one copied from a client) instead of this PC's - with -Print
param([switch]$Watch, [int]$Minutes = 1440, [switch]$Report, [string]$Phase = 'sunshine-manual', [switch]$Print, [string]$LogFile)
. (Join-Path $PSScriptRoot 'Common.ps1')
$ErrorActionPreference = 'Continue'
$os = Get-CimInstance Win32_OperatingSystem
$bootTime = $os.LastBootUpTime
$MaxReports = 40

. (Join-Path $PSScriptRoot 'SunshineClient-Lib.ps1')   # Get-SunshineInstances, Get-ActiveSunshine, Read-LogBytes, ConvertFrom-Log, $reStart / $reEnd / $reLaunch

# key facts of one stream (or of the whole log when there was none): what the customer asked for, what Sunshine used
function Get-SessionFacts($lines) {
  $f = [ordered]@{ start = ''; end = ''; app = ''; client_res = ''; client_fps = ''; display = ''; gpu = ''; desktop = ''; capture = ''; capture_way = ''; hdr = ''; encoder = ''; vdd = ''; audio = ''; mic = ''; adapter_off = ''; errors = 0; warnings = 0; last_error = '' }
  $vdd = @(); $enc = @(); $disp = New-Object System.Collections.Generic.List[string]; $vddUsed = $false; $vddMode = ''
  foreach ($x in $lines) {
    $t = $x.Text
    if ($t -match $reStart -and -not $f.start) { $f.start = $x.Time.ToString('yyyy-MM-dd HH:mm:ss') }
    if ($t -match $reEnd) { $f.end = $x.Time.ToString('HH:mm:ss') }
    if ($t -match 'Executing(?: cmd)? \[([^\]]+)\]|Executing: \[([^\]]+)\]') { $f.app = ($Matches[1] + $Matches[2]).Trim() }
    # 21 Nov 2026: the ZakoVDD apps have no command, only the prep-cmd that turns the other virtual display off (apps.json)
    if (-not $f.app -and $t -match "Executing Do Cmd: .*FriendlyName 'Virtual Display Driver'") { $f.app = 'ZakoVDD app (prep-cmd)' }
    if ($t -match 'clientViewport\):\s*(.+)$') { $f.client_res = $Matches[1].Trim() }
    if ($t -match 'Client framerate:\s*(.+)$') { $f.client_fps = $Matches[1].Trim() }
    # every display this stream asked for / captured, in order (a stream that moved between screens shows them all)
    if ($t -match '(?:Session using specified display|Launch session will use specified display|Capturing display|Using client-specified display):?\s*\[?([^\]\s]+)\]?') { $d = $Matches[1].Trim(); if (-not $disp.Contains($d)) { $disp.Add($d) } }
    # 21 Nov 2026: the shop's Sunshine logs its virtual screen in Thai ("สร้างจอภาพเสมือนสำเร็จ" = created, "ใช้จอเสมือนเดิม" =
    # reused, "requested WxH@NHz" = the mode it was given) - before this the "display" key stayed empty on every PC
    if ($t -match 'สร้างจอภาพเสมือนสำเร็จ|ตั้งค่าอุปกรณ์ VDD สำเร็จ|VDD extended topology is ready|Created virtual display') { $vddUsed = $true }
    if ($t -match 'ใช้จอเสมือนเดิม[^:]*:\s*(\S+)') { $vddUsed = $true; $vddMode = $Matches[1] + 'Hz (reused)' }
    if ($t -match 'SETMODES: .*requested (\d+x\d+@\d+Hz)') { $vddUsed = $true; $vddMode = $Matches[1] }
    if ($t -match 'ปิดการทำงานอะแดปเตอร์จอ[^:]*:\s*(\S+)') { $f.adapter_off = $Matches[1] + ' (display_disable_devices, not turned back on)' }
    if ($t -match 'Desktop resolution \[([^\]]+)\].*Display refresh rate \[([^\]]+)\]') { $f.desktop = "$($Matches[1]) $($Matches[2])" }
    elseif ($t -match 'Desktop resolution \[([^\]]+)\]') { $f.desktop = $Matches[1] }
    if ($t -match 'Device Description : ([^,]+).*Capture: (\d+x\d+)') { $f.gpu = $Matches[1].Trim(); if (-not $f.capture) { $f.capture = $Matches[2] } }
    if ($t -match '^HDR: ([^,]+)') { $f.hdr = $Matches[1] }
    if ($t -match 'Capture size(?: changed)? \[([^\]]+)\]|Capture size\s*:\s*(.+)$') { $f.capture = ($Matches[1] + $Matches[2]).Trim() }
    if ($t -match '(?i)using DDX capture|WGC capture active|AMD Direct Capture|\[vdd_capture\] opened|Desktop Duplication') { $f.capture_way = $t.Substring(0, [Math]::Min(80, $t.Length)) }
    if ($t -match '(?i)NvEnc: created encoder|Found .*encoder|encoder.*(selected|chosen|using)|AMF:|QuickSync|qsv') { $enc += $t.Substring(0, [Math]::Min(90, $t.Length)) }
    if ($t -match '(?i)\bvdd\b|zakovdd|virtual display') { $vdd += $t.Substring(0, [Math]::Min(90, $t.Length)) }
    if ($t -match '(?i)audio sink|Resetting sink to|Audio capture format') { $f.audio = $t.Substring(0, [Math]::Min(90, $t.Length)) }
    if ($t -match '(?i)mic sink open|Client mic:|0JayMic|Parsec mic') { $f.mic = $t.Substring(0, [Math]::Min(90, $t.Length)) }
    # 9 Dec 2026: Sunshine logs some harmless things as "Error" ($SunBenign, SunshineClient-Lib) - counted as warnings, so the
    # console no longer shows 24 of 30 PCs "with errors" for a missing HDR / AV1 encoder or a denied internet scanner
    if ($x.Level -match '^(Error|Fatal)$' -and $t -notmatch $SunBenign) { $f.errors++; $f.last_error = $t.Substring(0, [Math]::Min(120, $t.Length)) } elseif ($x.Level -match '^(Warning|Error|Fatal)$') { $f.warnings++ }
  }
  if ($enc) { $f.encoder = $enc[-1] }
  if ($vddUsed) { $disp.Add($(if ($vddMode) { "ZakoVDD $vddMode" } else { 'ZakoVDD (virtual screen)' })) }
  # the Desktop app on the screen already there names no display: say which one it streamed
  if (-not $disp.Count -and $f.desktop -and $f.start) { $disp.Add("current screen $($f.desktop)") }
  $f.display = $disp -join ' > '
  if ($vdd) { $f.vdd = $vdd[-1] }
  $f
}
# the log cut into streams: a stream runs from its launch ($reLaunch) to the next launch after its end lines; what lies outside
# any stream is one "outside" part
function Split-Sessions($lines) {
  $parts = New-Object System.Collections.Generic.List[object]
  $out = [pscustomobject]@{ IsSession = $false; Lines = (New-Object System.Collections.Generic.List[object]) }; $parts.Add($out)
  $cur = $out; $ended = $false
  foreach ($x in $lines) {
    if ($x.Text -match $reLaunch -and (-not $cur.IsSession -or $ended)) {
      $cur = [pscustomobject]@{ IsSession = $true; Lines = (New-Object System.Collections.Generic.List[object]) }; $parts.Add($cur); $ended = $false
    } elseif ($cur.IsSession -and $ended -and $x.Level -match '^(Error|Fatal)$' -and $x.Time -gt $cur.Lines[$cur.Lines.Count - 1].Time.AddMinutes(2)) {
      $cur = $out                                                    # a later error with no stream: back to "outside"
    }
    $cur.Lines.Add($x)
    if ($cur.IsSession -and $x.Text -match $reEnd) { $ended = $true }
  }
  $parts
}
function Format-Facts($f) { ($f.GetEnumerator() | ForEach-Object { "$($_.Key)=" + ("$($_.Value)" -replace '\s+', ' ').Replace('|', '/') }) -join ' | ' }

# ---------- the PC: screens, devices, Windows logs ----------
function Get-DisplayState {
  $o = New-Object System.Collections.Generic.List[string]
  foreach ($v in @(Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue)) {
    $o.Add(("GPU {0} | driver {1} {2:yyyy-MM-dd} | status {3} | now {4}x{5} {6} Hz | PnP {7}" -f $v.Name, $v.DriverVersion, $v.DriverDate, $v.Status, $v.CurrentHorizontalResolution, $v.CurrentVerticalResolution, $v.CurrentRefreshRate, $v.PNPDeviceID))
  }
  foreach ($m in @(Get-CimInstance -Namespace root\wmi -ClassName WmiMonitorID -ErrorAction SilentlyContinue)) {
    $n = -join ($m.UserFriendlyName | Where-Object { $_ } | ForEach-Object { [char]$_ }); $mk = -join ($m.ManufacturerName | Where-Object { $_ } | ForEach-Object { [char]$_ })
    $o.Add("monitor $n ($mk) active=$($m.Active) | $($m.InstanceName)")
  }
  foreach ($c in @(Get-CimInstance -Namespace root\wmi -ClassName WmiMonitorConnectionParams -ErrorAction SilentlyContinue)) { $o.Add("monitor connection $($c.InstanceName) | VideoOutputTechnology=$($c.VideoOutputTechnology) active=$($c.Active)") }
  # what Sunshine itself can capture: its own DXGI / audio listing tools, when it ships them
  foreach ($tool in 'dxgi-info.exe', 'audio-info.exe') {
    $exe = $null; foreach ($i in @(Get-SunshineInstances)) { $c = Join-Path $i.Dir "tools\$tool"; if (Test-Path -LiteralPath $c) { $exe = $c; break } }
    if (-not $exe) { continue }
    $tmp = Join-Path $env:TEMP "osync-$tool-$PID.txt"
    try {
      $p = Start-Process -FilePath $exe -WindowStyle Hidden -RedirectStandardOutput $tmp -PassThru -ErrorAction Stop
      if (-not $p.WaitForExit(15000)) { try { $p.Kill() } catch { } }
      $o.Add("--- $tool ($exe)"); Get-Content -LiteralPath $tmp -ErrorAction SilentlyContinue | Select-Object -First 80 | ForEach-Object { $o.Add("  $_") }
    } catch { $o.Add("--- $tool failed: $($_.Exception.Message)") } finally { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
  }
  $o
}
# display / audio / input / virtual devices with status, problem code, driver (2 CIM queries: Get-PnpDeviceProperty per device took 2 min)
$ProblemText = @{ 1 = 'not configured'; 3 = 'driver corrupt / low memory'; 10 = 'cannot start'; 12 = 'no free resources'; 14 = 'restart needed'; 18 = 'reinstall drivers'; 19 = 'registry error'; 21 = 'being removed'; 22 = 'disabled'; 24 = 'not present / not working'; 28 = 'no driver installed'; 31 = 'not working (driver could not load)'; 32 = 'driver service disabled'; 37 = 'driver failed DriverEntry'; 39 = 'driver missing or corrupt'; 43 = 'stopped: reported a problem'; 45 = 'not connected'; 48 = 'blocked'; 52 = 'driver signature not verified' }
function Get-DriverState {
  $o = New-Object System.Collections.Generic.List[string]
  # Display / Monitor / audio / mouse / keyboard / pads: all of them; System / USB / HID / software devices: only the virtual ones
  $want = '(?i)vdd|zako|mtt|\bidd|indirect|parsec|vigem|nefarius|vb-audio|womic|wo mic|ldv|ldscp|scp virtual|sunshine|basic display|virtual (display|audio|keyboard|mouse|gamepad|bus)|steam streaming|xbox|gamepad|game controller'
  $drv = @{}; foreach ($s in @(Get-CimInstance Win32_PnPSignedDriver -ErrorAction SilentlyContinue)) { if ($s.DeviceID) { $drv[$s.DeviceID.ToUpper()] = $s } }
  $ent = @{}; foreach ($e in @(Get-CimInstance Win32_PnPEntity -ErrorAction SilentlyContinue)) { if ($e.PNPDeviceID) { $ent[$e.PNPDeviceID.ToUpper()] = $e } }
  $devs = @(Get-PnpDevice -ErrorAction SilentlyContinue | Where-Object { "$($_.Class)" -in 'Display', 'Monitor', 'MEDIA', 'AudioEndpoint', 'XnaComposite', 'Mouse', 'Keyboard' -or ("$($_.Class)" -in 'HIDClass', 'System', 'USB', 'SoftwareDevice' -and "$($_.FriendlyName) $($_.InstanceId)" -match $want) })
  foreach ($d in @($devs | Where-Object Present | Sort-Object Class, FriendlyName)) {
    $k = "$($d.InstanceId)".ToUpper(); $s = $drv[$k]; $pc = 0; if ($ent[$k]) { $pc = [int]$ent[$k].ConfigManagerErrorCode }
    $o.Add(("{0,-13} {1} | {2} | problem {3}{4} | driver {5} {6:yyyy-MM-dd} {7} {8} | {9}" -f $d.Class, $d.FriendlyName, $d.Status, $pc, $(if ($pc) { " ($($ProblemText[$pc]))" }), $s.DriverVersion, $s.DriverDate, $s.DriverProviderName, $s.InfName, $d.InstanceId))
  }
  # not present = hardware of other PCs / old devices remembered by the image: one line per class
  foreach ($g in @($devs | Where-Object { -not $_.Present } | Group-Object Class)) { $o.Add("not present  $($g.Name): " + ((@($g.Group | Group-Object FriendlyName | ForEach-Object { "$($_.Name) x$($_.Count)" })) -join ', ')) }
  foreach ($s in @(Get-CimInstance Win32_SystemDriver -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '(?i)vdd|zako|mtt|idd|vigem|parsec|vbaudio|wovad|ldv|ldscp|nvlddmkm|amdkmdag|igfx|BasicDisplay|IndirectKmd|WUDFRd' })) { $o.Add("driver service $($s.Name): $($s.State) $($s.StartMode) | $($s.PathName)") }
  $o
}
function Get-WindowsLogs([datetime]$since) {
  $o = New-Object System.Collections.Generic.List[string]
  $ev = @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; StartTime = $since } -ErrorAction SilentlyContinue | Where-Object {
      $_.ProviderName -match '(?i)^Display$|nvlddmkm|amdkmdag|amdwddmg|igfx|dxgkrnl|Kernel-PnP|UserPnp|DriverFrameworks|IddCx|Audio|WUDF' -or
      ($_.ProviderName -match 'Service Control Manager' -and "$($_.Message)" -match '(?i)sunshine|vigem|parsec|zako|vdd|audio|wovad') -or
      "$($_.Message)" -match '(?i)sunshine|zakovdd|virtual display|mttvdd|vigem|parsec|vb-audio|womic' })
  $o.Add("System log since $($since.ToString('yyyy-MM-dd HH:mm:ss')): $($ev.Count) events (display, GPU, PnP, audio, virtual drivers); the same message repeated = one line with its count")
  $grp = @($ev | Sort-Object TimeCreated | Group-Object { "$($_.ProviderName)|$($_.Id)|$("$($_.Message)" -replace '\s+', ' ')" } | Sort-Object { $_.Group[-1].TimeCreated })
  foreach ($g in @($grp | Select-Object -Last 80)) {
    $e = $g.Group[-1]; $m = "$($e.Message)" -replace '\s+', ' '; if ($m.Length -gt 300) { $m = $m.Substring(0, 300) }
    $when = if ($g.Count -gt 1) { "{0:MM-dd HH:mm:ss}..{1:MM-dd HH:mm:ss} x{2}" -f $g.Group[0].TimeCreated, $e.TimeCreated, $g.Count } else { "{0:MM-dd HH:mm:ss}" -f $e.TimeCreated }
    $o.Add(("{0} {1} {2} id={3}: {4}" -f $when, $e.LevelDisplayName, $e.ProviderName, $e.Id, $m))
  }
  $ap = @(Get-WinEvent -FilterHashtable @{ LogName = 'Application'; StartTime = $since } -ErrorAction SilentlyContinue | Where-Object { $_.Id -in 1000, 1001, 1002, 1026 -and "$($_.Message)" -match '(?i)sunshine|moonlight|zako|vdd' })
  foreach ($e in $ap | Select-Object -Last 10) { $m = "$($e.Message)" -replace '\s+', ' '; if ($m.Length -gt 400) { $m = $m.Substring(0, 400) }; $o.Add(("{0:HH:mm:ss} Application {1} id={2}: {3}" -f $e.TimeCreated, $e.ProviderName, $e.Id, $m)) }
  # setupapi: device installs since $since for displays / monitors / virtual / input / audio devices (title, result, problems)
  $sa = Join-Path $env:windir 'INF\setupapi.dev.log'
  if (Test-Path -LiteralPath $sa) {
    $lines = @(Get-Content -LiteralPath $sa -Tail 6000 -ErrorAction SilentlyContinue); $keep = $false; $title = ''; $n = 0
    $o.Add("setupapi.dev.log: device installs since $($since.ToString('yyyy-MM-dd HH:mm')) (display, monitor, virtual, input, audio)")
    foreach ($l in $lines) {
      if ($l -match '^>>>\s+\[') { $title = $l; $keep = $false; continue }
      if ($title -and $l -match '^>>>\s+Section start (\d{4}/\d\d/\d\d \d\d:\d\d:\d\d)') {
        $st = [datetime]::ParseExact($Matches[1], 'yyyy/MM/dd HH:mm:ss', $null)
        $keep = $st -ge $since -and $title -match '(?i)display|monitor|vdd|zako|mtt|idd|vigem|parsec|vb-audio|womic|ldv|ldscp|nvidia|amd|igfx|hid|xbox|audio|swd\\'
        if ($keep) { $o.Add("  $($title.Trim()) $($Matches[1])"); $n++ }; $title = ''; continue
      }
      if ($keep -and ($l -match '^<<<\s+\[Exit status' -or $l -match '(?i)!!!|fail|error 0x|problem|reboot|restart required')) { $o.Add("    $($l.Trim())"); $n++ }
      if ($n -ge 120) { $o.Add('  ... (cut at 120 lines)'); break }
    }
  }
  # virtual display drivers' own logs, if they write any
  foreach ($f in @(Get-ChildItem 'C:\VirtualDisplayDriver', 'C:\ProgramData\ZakoVDD', 'C:\ProgramData\Zako', "$env:windir\Temp" -File -Force -ErrorAction SilentlyContinue | Where-Object { $_.Extension -in '.log', '.txt' -and $_.Name -match '(?i)vdd|zako|idd|virtual' -and $_.LastWriteTime -gt $since })) { $o.Add("--- $($f.FullName) (last 40 lines)"); Get-Content -LiteralPath $f.FullName -Tail 40 -ErrorAction SilentlyContinue | ForEach-Object { $o.Add("  $_") } }
  $o
}

# ---------- one report ----------
function New-SunshineReport([string]$ph, [datetime]$from, $inst, $lines) {
  $o = New-Object System.Collections.Generic.List[string]
  $o.Add("OSLink report  $env:COMPUTERNAME  phase=$ph  now=$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')  boot=$($bootTime.ToString('HH:mm:ss'))  user=$([Security.Principal.WindowsIdentity]::GetCurrent().Name)")
  $o.Add("Windows $($os.Caption) build $($os.BuildNumber) | boot $($bootTime.ToString('yyyy-MM-dd HH:mm:ss')) | this report covers the log from $(if ($from -gt [datetime]::MinValue) { $from.ToString('yyyy-MM-dd HH:mm:ss') } else { 'its start' })$(if ($LogFile) { " | log file given: $LogFile" })")
  $o.Add(''); $o.Add('===== SESSION / OUTSIDE (one line per stream + one for the lines outside streams; key=value, Tool-SunshineLogs.ps1 reads these)')
  $n = 0
  foreach ($p in @(Split-Sessions $lines)) {
    if (-not $p.IsSession -and -not $p.Lines.Count) { continue }
    $f = Get-SessionFacts $p.Lines
    if ($p.IsSession) { $n++; $o.Add("SESSION n=$n | " + (Format-Facts $f)) } else { $f.Remove('start'); $f.Remove('end'); $o.Add("OUTSIDE lines=$($p.Lines.Count) | " + (Format-Facts $f)) }
  }
  if (-not $n) { $o.Add('SESSION none - no stream in this part of the log') }
  $o.Add(''); $o.Add('===== Sunshine on this PC')
  foreach ($i in @(Get-SunshineInstances)) { $o.Add("$(if ($inst -and $i.Dir -ieq $inst.Dir) { '* ' } else { '  ' })$($i.Dir) | version $($i.Version) | running $($i.Running) pid $($i.Pid) | service $($i.Service) | $(if ($i.Shop) { "shop's Sunshine0J" } else { "the PC's own" }) | log $($i.Log)") }
  if ($inst) {
    if ($inst.Pid) { foreach ($c in @(Get-NetTCPConnection -OwningProcess $inst.Pid -State Listen -ErrorAction SilentlyContinue)) { $o.Add("  listening TCP $($c.LocalAddress):$($c.LocalPort)") }; foreach ($u in @(Get-NetUDPEndpoint -OwningProcess $inst.Pid -ErrorAction SilentlyContinue | Select-Object -First 12)) { $o.Add("  UDP $($u.LocalAddress):$($u.LocalPort)") } }
    if (Test-Path -LiteralPath $inst.Conf) {
      $o.Add("--- $($inst.Conf) (settings; the 72 machine profiles shortened)")
      foreach ($l in [IO.File]::ReadAllLines($inst.Conf)) {
        if ($l -match '^\s*#' -or -not $l.Trim()) { continue }
        if ($l -match '^\s*shop_ip_profiles\s*=') { $o.Add("  shop_ip_profiles = <$(([regex]::Matches($l, '"ip"')).Count) machines>"); continue }
        if ($l -match '^\s*([^=]*(pass|token|secret|api_?key|(^|_)pin(_|\s|$))[^=]*)=') { $o.Add("  $($Matches[1].Trim()) = <hidden>"); continue }
        $o.Add("  $l")
      }
    }
    # how the shop's Sunshine was started at boot (Client-Sunshine0J.ps1)
    $sj = 'C:\Users\Public\OSYNC-Sunshine0J.log'
    if ($inst.Shop -and (Test-Path -LiteralPath $sj)) { $o.Add("--- $sj (last 25 lines)"); Get-Content -LiteralPath $sj -Tail 25 -ErrorAction SilentlyContinue | ForEach-Object { $o.Add("  $_") } }
    # the switch from the service to the full Sunshine at logon (Client-SunshineFull.ps1, 21 Nov 2026: the microphone)
    $sf = 'C:\Users\Public\OSYNC-SunshineFull.log'
    if (Test-Path -LiteralPath $sf) { $o.Add("--- $sf (last 15 lines)"); Get-Content -LiteralPath $sf -Tail 15 -ErrorAction SilentlyContinue | ForEach-Object { $o.Add("  $_") } }
    foreach ($p in @(Get-CimInstance Win32_Process -Filter "Name='sunshine.exe'" -ErrorAction SilentlyContinue)) {
      $ow = Invoke-CimMethod -InputObject $p -MethodName GetOwner -ErrorAction SilentlyContinue
      $o.Add("  sunshine.exe pid $($p.ProcessId) runs as $(if ($ow -and $ow.User) { "$($ow.Domain)\$($ow.User)" } else { '?' }) (SYSTEM = the service, a user = full Sunshine) | $($p.ExecutablePath)")
    }
    $apps = Join-Path (Split-Path -Parent $inst.Conf) 'apps.json'
    if (Test-Path -LiteralPath $apps) { try { $aj = Get-Content -LiteralPath $apps -Raw -Encoding UTF8 | ConvertFrom-Json; $o.Add("  apps: " + ((@($aj.apps) | ForEach-Object { "$($_.name)$(if ($_.'use-vdd') { ' [VDD]' })" }) -join ' ; ')) } catch { } }
  }
  # the short parts first, the long Sunshine log last (the master's reader stops there: SunshineLog-Lib.ps1)
  $o.Add(''); $o.Add('===== Screens / GPUs now'); foreach ($l in Get-DisplayState) { $o.Add($l) }
  $o.Add(''); $o.Add('===== Devices and drivers (display, monitor, audio, input, virtual)'); foreach ($l in Get-DriverState) { $o.Add($l) }
  $o.Add(''); $o.Add('===== Errors and warnings in the log (newest 60)')
  foreach ($x in @($lines | Where-Object { $_.Level -match '^(Error|Fatal|Warning)$' } | Select-Object -Last 60)) { $o.Add($x.Raw.Substring(0, [Math]::Min(400, $x.Raw.Length))) }
  $o.Add(''); $o.Add('===== Windows logs'); foreach ($l in Get-WindowsLogs $(if ($from -gt $bootTime) { $from.AddMinutes(-2) } else { $bootTime })) { $o.Add($l) }
  $o.Add(''); $o.Add("===== Sunshine log lines ($(@($lines).Count) in this part of the log; at most the last 1500)")
  foreach ($x in @($lines | Select-Object -Last 1500)) { $o.Add($x.Raw.Substring(0, [Math]::Min(600, $x.Raw.Length))) }
  $o -join "`r`n"
}
function Send-Report([string]$text) {
  if ($text.Length -gt 1500000) { $text = $text.Substring(0, 1500000) + "`r`n... (cut at 1.5 M characters; the master takes 2 MB)" }
  if ($Print) { Write-Output $text; return }
  $ip = Get-Setting 'MasterIP' ''
  if (-not $ip) { Write-Host 'no MasterIP in settings - not sent'; return }
  try { Invoke-WebRequest -Uri "http://${ip}:$(Get-Setting 'ClientReportPort' '4670')/sunshine-report" -Method Post -Body ([Text.Encoding]::UTF8.GetBytes($text)) -ContentType 'text/plain; charset=utf-8' -UseBasicParsing -TimeoutSec 20 | Out-Null; Write-Host "sent $($text.Length) chars to $ip" } catch { Write-Host "send failed: $($_.Exception.Message)" }
}
function Get-LinesSince($inst, [datetime]$from) {
  if (-not $inst -or -not (Test-Path -LiteralPath $inst.Log)) { return @() }
  @(ConvertFrom-Log (Read-LogBytes $inst.Log 0).Text | Where-Object { $_.Time -ge $from })
}

function New-FileInstance { $d = Split-Path -Parent ([IO.Path]::GetFullPath($LogFile)); [pscustomobject]@{ Dir = $d; Exe = ''; Version = ''; Conf = (Join-Path $d 'sunshine.conf'); Log = $LogFile; Running = $false; Pid = 0; Service = ''; Shop = $false } }
# ---------- one report now ----------
if (-not $Watch) {
  # a log copied from a client: read it whole; the PC parts of the report are THIS PC's
  if ($LogFile) { $inst = New-FileInstance; $from = [datetime]::MinValue } else { $inst = Get-ActiveSunshine; $from = $bootTime }
  $lines = @(Get-LinesSince $inst $from)
  Send-Report (New-SunshineReport $Phase $from $inst $lines)
  exit 0
}

# ---------- watch ----------
# every 10 s: read what Sunshine added to its log; a stream start -> report 2 min later, its end lines -> report 20 s later
$until = (Get-Date).AddMinutes($Minutes); $sent = 0; $errSent = 0; $stopSent = 0
$inst = $null; $pos = 0L; $nextFind = [datetime]::MinValue
$bootDue = $bootTime.AddMinutes(4); $bootSent = $false
$sessStart = $null; $sessDue = $null; $endDue = $null; $errDue = $null; $errFrom = $null; $goneAt = $null
function Send-Phase([string]$ph, [datetime]$from) { $l = @(Get-LinesSince $inst $from); Send-Report (New-SunshineReport $ph $from $inst $l); $script:sent++ }
while ((Get-Date) -lt $until -and $sent -lt $MaxReports) {
  $now = Get-Date
  # the Sunshine to follow: the running one; look again (at most once a minute) when it is not running any more
  $alive = $inst -and $inst.Pid -and (Get-Process -Id $inst.Pid -ErrorAction SilentlyContinue)
  if ($LogFile) { if (-not $inst) { $inst = New-FileInstance } }                # tests: follow that file
  elseif (-not $alive -and $now -ge $nextFind) {
    # gone: first look for a new one (at logon Client-SunshineFull.ps1 swaps the service's sunshine.exe for the full one in
    # seconds - not a crash); still none a minute later = report it
    $n = Get-ActiveSunshine
    if ($n -and $n.Running) {
      if ($inst -and $inst.Pid) { Write-Host "Sunshine pid $($inst.Pid) replaced by pid $($n.Pid)" }
      if (-not $inst -or $n.Log -ne $inst.Log) { $pos = 0L }; $inst = $n; $goneAt = $null
    } else {
      if ($inst -and $inst.Pid -and -not $goneAt) { $goneAt = $now }
      if ($goneAt -and $now -ge $goneAt.AddSeconds(60) -and $stopSent -lt 3) { Send-Phase 'sunshine-stopped' $goneAt.AddMinutes(-3); $stopSent++; $inst.Pid = 0; $goneAt = $null }
      if ($n -and -not $inst) { $inst = $n; $pos = 0L }
    }
    $nextFind = $now.AddSeconds(20)
  }
  if ($inst -and (Test-Path -LiteralPath $inst.Log)) {
    $r = Read-LogBytes $inst.Log $pos
    if ($r.End -lt $pos) { $pos = 0L }                             # a new, shorter log: Sunshine started again
    $new = if ($r.Text) { @(ConvertFrom-Log $r.Text) } else { @() }
    $pos = $r.End
    foreach ($x in $new) {
      $t = if ($x.Time -gt [datetime]::MinValue) { $x.Time } else { $now }
      if ($x.Text -match $reStart) { $sessStart = $t; $sessDue = $now.AddSeconds(120); $endDue = $null }
      elseif ($sessStart -and $x.Text -match $reEnd) { if (-not $endDue) { $endDue = $now.AddSeconds(20) } }
      elseif (-not $sessStart -and $x.Level -match '^(Error|Fatal)$' -and -not $errDue -and $errSent -lt 5) { $errFrom = $t.AddMinutes(-1); $errDue = $now.AddSeconds(60) }
    }
  }
  $now = Get-Date
  if (-not $bootSent -and $now -ge $bootDue) { Send-Phase 'sunshine-boot' $bootTime; $bootSent = $true }
  # the stream's launch (display / app) comes before "New streaming session started": start the report 3 min earlier
  if ($sessDue -and $now -ge $sessDue) { Send-Phase 'sunshine-session' $sessStart.AddMinutes(-3); $sessDue = $null }
  if ($endDue -and $now -ge $endDue -and -not $sessDue) { Send-Phase 'sunshine-end' $sessStart.AddMinutes(-3); $sessStart = $null; $endDue = $null }
  if ($errDue -and $now -ge $errDue) { Send-Phase 'sunshine-error' $errFrom; $errDue = $null; $errSent++ }
  Start-Sleep -Seconds 10
}
