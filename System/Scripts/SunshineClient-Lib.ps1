# SunshineClient-Lib.ps1 - CLIENT: where this PC's Sunshine is and what its log says (21 Nov 2026). Dot-source after Common.ps1.
# Used by Client-SunshineLog.ps1 (the log reports) and Client-FiveMVoice.ps1 (is a customer streaming in right now?). Reads only.
# ---------- the Sunshine on this PC ----------
# every folder with a sunshine.exe: the shop's (Tools\Sunshine0J), the PC's own installs, and where a running one / its service is
function Get-SunshineInstances {
  $dirs = New-Object System.Collections.Generic.List[string]
  foreach ($d in @((Join-Path $ToolsDir 'Sunshine0J'), 'C:\Program Files\Sunshine', 'C:\Sunshine') + @(Get-ChildItem 'C:\Users\*\Sunshine' -Directory -ErrorAction SilentlyContinue | ForEach-Object FullName)) { $dirs.Add($d) }
  foreach ($p in @(Get-CimInstance Win32_Process -Filter "Name='sunshine.exe'" -ErrorAction SilentlyContinue)) { if ($p.ExecutablePath) { $dirs.Add((Split-Path -Parent $p.ExecutablePath)) } }
  foreach ($s in @(Get-CimInstance Win32_Service -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '(?i)sunshine' -or $_.PathName -match '(?i)sunshine' })) {
    $m = [regex]::Match("$($s.PathName)", '^\s*"?([^"]+?\.exe)'); if ($m.Success) { $sd = Split-Path -Parent $m.Groups[1].Value; if ((Split-Path -Leaf $sd) -ieq 'tools') { $sd = Split-Path -Parent $sd }; $dirs.Add($sd) }
  }
  $seen = @{}
  foreach ($d in $dirs) {
    $k = $d.TrimEnd('\').ToLower(); if ($seen[$k]) { continue }; $seen[$k] = 1
    $exe = Join-Path $d 'sunshine.exe'; if (-not (Test-Path -LiteralPath $exe)) { continue }
    $conf = Join-Path $d 'config\sunshine.conf'
    $log = Join-Path $d 'config\sunshine.log'
    if (Test-Path -LiteralPath $conf) { $lp = ([regex]::Match([IO.File]::ReadAllText($conf), '(?m)^\s*log_path\s*=\s*(.+?)\s*$')).Groups[1].Value; if ($lp) { $log = if ([IO.Path]::IsPathRooted($lp)) { $lp } else { Join-Path (Join-Path $d 'config') $lp } } }
    $run = @(Get-CimInstance Win32_Process -Filter "Name='sunshine.exe'" -ErrorAction SilentlyContinue | Where-Object { $_.ExecutablePath -and $_.ExecutablePath -ieq $exe })
    $svc = @(Get-CimInstance Win32_Service -ErrorAction SilentlyContinue | Where-Object { "$($_.PathName)" -like "*$d*" })
    [pscustomobject]@{ Dir = $d; Exe = $exe; Version = "$((Get-Item -LiteralPath $exe).VersionInfo.ProductVersion)"; Conf = $conf; Log = $log
      Running = [bool]$run.Count; Pid = $(if ($run.Count) { $run[0].ProcessId } else { 0 }); Service = (($svc | ForEach-Object { "$($_.Name)=$($_.State)/$($_.StartMode)" }) -join ', ')
      Shop = ($d -ieq (Join-Path $ToolsDir 'Sunshine0J')) }
  }
}
function Get-ActiveSunshine { $all = @(Get-SunshineInstances); $r = @($all | Where-Object Running); if ($r.Count) { return $r[0] }; @($all | Where-Object { Test-Path -LiteralPath $_.Log } | Sort-Object { (Get-Item -LiteralPath $_.Log).LastWriteTime } -Descending)[0] }

# ---------- the log ----------
# the file is open in Sunshine: read with FileShare.ReadWrite; from byte $From (the watcher keeps its place)
function Read-LogBytes([string]$file, [long]$from) {
  $fs = $null
  try {
    $fs = New-Object IO.FileStream($file, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]'ReadWrite, Delete')
    if ($from -gt $fs.Length) { $from = 0 }
    [void]$fs.Seek($from, 'Begin'); $sr = New-Object IO.StreamReader($fs, [Text.Encoding]::UTF8)
    [pscustomobject]@{ Text = $sr.ReadToEnd(); End = $fs.Length }
  } catch { [pscustomobject]@{ Text = ''; End = $from } } finally { if ($fs) { $fs.Dispose() } }
}
# "[2026-11-20 22:37:07.839]: Info: text" -> Time / Level / Text (a line without a time belongs to the line before)
function ConvertFrom-Log([string]$text) {
  $out = New-Object System.Collections.Generic.List[object]
  foreach ($l in ($text -split "`r?`n")) {
    if (-not $l) { continue }
    $m = [regex]::Match($l, '^\[(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d)(?:\.\d+)?\]:\s*(\w+):\s?(.*)$')
    if ($m.Success) { $out.Add([pscustomobject]@{ Time = [datetime]::ParseExact($m.Groups[1].Value, 'yyyy-MM-dd HH:mm:ss', $null); Level = $m.Groups[2].Value; Text = $m.Groups[3].Value; Raw = $l }) }
    elseif ($out.Count) { $last = $out[$out.Count - 1]; $last.Raw += "`n" + $l; $last.Text += ' ' + $l.Trim() }
    else { $out.Add([pscustomobject]@{ Time = [datetime]::MinValue; Level = ''; Text = $l; Raw = $l }) }
  }
  $out
}
$reStart = 'New streaming session started'
$reEnd = 'Session ended \[|Stopping streaming session|CLIENT DISCONNECTED|: Ping Timeout|Initial Ping Timeout|Control-only session ended|Changing display topology back|Changing display modes back|Executing Undo Cmd|App did not respond|Process terminated'
# 9 Dec 2026: "Error" lines that are harmless on shop PCs (fleet check of 48 h, 30 PCs): the virtual screen has no HDR, the AMD
# encoder probe for AV1 (codec 2) when the card has none, the service's admin-token check, a denied web-page visit from the
# internet (Sunshine's own LAN-only rule working). Client-SunshineLog counts them as warnings; the master ignores them too.
$SunBenign = 'HDR state cannot be changed|AMF: CreateComponent failed for codec 2|Failed to verify token membership for administrative access|Web UI: \[[^\]]+\] -- denied|nvprefs: NvAPI_DRS_CreateSession\(\) failed'
# a stream begins at its launch (display chosen, app started, resolution asked - BEFORE "New streaming session started")
$reLaunch = 'Launch request from IP|Launch session will use specified display|Executing \[|Executing: \[|Client requested stream resolution|New streaming session started|Exiting Away Mode'
# is a customer streaming in right now? the last stream start in the log comes after the last end line (and after boot)
function Test-SunshineStreaming($inst) {
  if (-not $inst -or -not (Test-Path -LiteralPath $inst.Log)) { return $false }
  $lines = @(ConvertFrom-Log (Read-LogBytes $inst.Log 0).Text)
  $boot = (Get-CimInstance Win32_OperatingSystem).LastBootUpTime
  $ls = -1; $le = -1
  for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i].Text -match $reStart) { $ls = $i } elseif ($lines[$i].Text -match $reEnd) { $le = $i } }
  $ls -ge 0 -and $ls -gt $le -and $lines[$ls].Time -ge $boot
}
