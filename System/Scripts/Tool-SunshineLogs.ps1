# Tool-SunshineLogs.ps1 - MASTER, READ ONLY (OSYNC.bat > 7 Tools > 26): what the customers' Sunshine streams reached, from the
# reports the clients send (Client-SunshineLog.ps1, Settings ClientSunshineLog=on; kept in C:\ProgramData\OSYNC\ClientReports\
# Sunshine). 21 Nov 2026, the owner: which screens can a stream reach, which errors - collect everything, fix nothing yet.
#   Tool-SunshineLogs.ps1                  every PC of the last 24 h: streams, screens reached, errors, device problems
#   Tool-SunshineLogs.ps1 -Pc KORI12       that PC: each stream, the errors, the screens / GPUs, the device problems
#   -Hours 72                              look further back          -Open   open the PC's newest report in Notepad
# The summary is also written to C:\ProgramData\OSYNC\ClientReports\Sunshine-summary.txt.
param([string]$Pc = '', [int]$Hours = 24, [switch]$Open)
. (Join-Path $PSScriptRoot 'Common.ps1')
. (Join-Path $PSScriptRoot 'SunshineLog-Lib.ps1')
$out = New-Object System.Collections.Generic.List[string]
function Say([string]$t, [string]$c = '') { $out.Add($t); if ($c) { Write-Host $t -ForegroundColor $c } else { Write-Host $t } }
function Cut([string]$s, [int]$n) { if ($s.Length -gt $n) { $s.Substring(0, $n - 1) + '~' } else { $s } }
$dir = Get-SunshineReportDir
if (-not (Test-Path -LiteralPath $dir)) {
  Write-Host "No Sunshine reports yet ($dir)." -ForegroundColor Yellow
  Write-Host '  1. Settings ClientSunshineLog=on (default on), the clients boot once (they send 4 min after boot and with every stream)'
  Write-Host '  2. The master''s report service must know /sunshine-report: OSYNC.bat as administrator once:'
  Write-Host '     powershell -ExecutionPolicy Bypass -File System\Scripts\Master-ClientReports.ps1 -Install   (restarts it)'
  exit 0
}

if ($Pc) {
  $reps = @(Get-SunshineReports $Hours $Pc)
  if (-not $reps.Count) { Write-Host "No Sunshine report from $Pc in the last $Hours h." -ForegroundColor Yellow; exit 0 }
  $last = $reps[0]
  Say "Sunshine on $($last.pc) ($($last.ip)) - $($reps.Count) reports in $Hours h, newest $($last.at.ToString('yyyy-MM-dd HH:mm')) ($($last.phase))" 'Cyan'
  Say "  Sunshine: $($last.sunshine)"
  Say '  Screens / GPUs (newest report):'; foreach ($s in $last.screens) { Say "    $s" }
  $st = @(Get-SunshineStreams $reps)
  Say ''; Say "  Streams: $($st.Count)" 'Cyan'
  foreach ($s in $st) {
    Say ("  {0} -> {1}  {2}" -f $s.start, $(if ($s.end) { $s.end } else { '(no end yet)' }), $s.app) $(if ($s.errors) { 'Yellow' } else { '' })
    Say "      customer asked: $(if ($s.client) { $s.client } else { '-' }) | screen used: $(if ($s.display) { $s.display } else { '-' }) | desktop $($s.desktop) | capture $($s.capture)"
    Say "      GPU $($s.gpu) | encoder $($s.encoder)$(if ($s.vdd) { " | VDD: $($s.vdd)" })"
    if ($s.errors -or $s.warnings) { Say "      errors $($s.errors), warnings $($s.warnings)$(if ($s.last_error) { " - last: $($s.last_error)" })" 'Yellow' }
  }
  $ou = @($reps | Where-Object { $_.outside -and [int]$_.outside.errors -gt 0 })
  if ($ou.Count) { Say ''; Say '  Errors outside streams (Sunshine start, VDD, encoder probing):' 'Yellow'; foreach ($r in $ou | Select-Object -First 5) { Say "    $($r.at.ToString('MM-dd HH:mm')) $($r.phase): $($r.outside.errors) errors - last: $($r.outside.last_error)" } }
  $err = @($reps | ForEach-Object { $_.errors } | Select-Object -Unique | Select-Object -First 25)
  if ($err.Count) { Say ''; Say '  Error lines (newest reports first, each once):' 'Yellow'; foreach ($e in $err) { Say "    $(Cut $e 220)" } }
  if ($last.problems.Count) { Say ''; Say '  Devices with a problem code (newest report):' 'Yellow'; foreach ($p in $last.problems) { Say "    $(Cut $p 220)" } } else { Say ''; Say '  Devices: no display / audio / input / virtual device with a problem code' }
  Say ''; Say "  Newest report: $($last.file)"
  if ($Open) { Start-Process notepad.exe $last.file }
  exit 0
}

$rows = @(Get-SunshinePcSummary $Hours | Sort-Object pc)
Say "Sunshine - $($rows.Count) PCs reported in the last $Hours h (Client-SunshineLog.ps1; details: Tools > 26 with -Pc KORIxx)" 'Cyan'
if (-not $rows.Count) { Say '  nothing yet: the clients send 4 min after boot and with every stream' }
Say ('{0,-8} {1,-11} {2,7} {3,-30} {4,-24} {5}' -f 'PC', 'report', 'streams', 'screens reached', 'last stream asked', 'problems')
foreach ($r in $rows) {
  $p = @()
  if ($r.streamsWithErrors) { $p += "$($r.streamsWithErrors) stream(s) with errors: $($r.lastStreamError)" }
  if ($r.outsideError) { $p += "outside streams: $($r.outsideError)" }
  if ($r.problems.Count) { $p += "$($r.problems.Count) device(s) with a problem code" }
  if ($r.sunshine -notmatch 'running True') { $p += 'Sunshine not running' }
  $ask = if ($r.lastStream) { $r.lastStream.client } else { '' }
  Say ('{0,-8} {1,-11} {2,7} {3,-30} {4,-24} {5}' -f $r.pc, $r.reportAt.ToString('MM-dd HH:mm'), $r.streams, (Cut $r.displays 30), (Cut $ask 24), (Cut ($p -join '; ') 120)) $(if ($p.Count) { 'Yellow' } else { '' })
}
$sum = Join-Path (Split-Path -Parent $dir) 'Sunshine-summary.txt'
[IO.File]::WriteAllLines($sum, [string[]]$out, (New-Object Text.UTF8Encoding $true))
Write-Host "-> $sum" -ForegroundColor DarkGray
exit 0
