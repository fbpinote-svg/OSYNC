# SunshineLog-Lib.ps1 - MASTER: reads the Sunshine reports the clients send (Client-SunshineLog.ps1 -> Master-ClientReports.ps1
# /sunshine-report -> C:\ProgramData\OSYNC\ClientReports\Sunshine\<ip>-<time>.txt). Used by Tool-SunshineLogs.ps1 (OSYNC.bat
# Tools > 26) and the admin console's "client PCs" page (Console-Server.ps1). Dot-source it; it changes nothing.
# harmless Sunshine "Error" lines (same list as $SunBenign in SunshineClient-Lib.ps1, which the master does not load)
# 11 Dec 2026: + "nvprefs: NvAPI error: NVAPI_API_NOT_INITIALIZED" (23 streams on 5 PCs - KORI17 has an AMD card: no NVIDIA driver
# profile to set, the stream used AMF and ran)
$SunBenignMaster = 'HDR state cannot be changed|AMF: CreateComponent failed for codec 2|Failed to verify token membership for administrative access|Web UI: \[[^\]]+\] -- denied|nvprefs: NvAPI_DRS_CreateSession\(\) failed|nvprefs: NvAPI error'
# 11 Dec 2026: "Failed to create display for \\.\DISPLAYn" comes 1-2 times while the ZakoVDD screen is being made, then the stream
# starts on it (36 of 36 such streams in 48 h had a hardware encoder; KORI07 01:27-02:55). Counted only when the stream then
# fell back to software encoding (KORI27 11 Dec 01:06: libx264, 85 errors) - see Test-SunStreamBad
$SunVddRetryMaster = 'Failed to create display for'
function Test-SunStreamBad($s) {
  $e = "$($s.last_error)"
  if ([int]$s.errors -le 0 -or $e -match $SunBenignMaster -or $e -match $SunMinorMaster) { return $false }
  if ($e -match $SunVddRetryMaster -and "$($s.encoder)" -and "$($s.encoder)" -notmatch 'libx26|\[software\]') { return $false }
  $true
}
# known and minor: the virtual screen keeps 1920x1080 when the customer's device asks another size - the stream goes on
$SunMinorMaster = 'Failed to configure display: Failed to set new display modes'
function Get-SunshineReportDir { if ($env:OSYNC_SUNSHINE_REPORTS) { return $env:OSYNC_SUNSHINE_REPORTS }; Join-Path $env:ProgramData 'OSYNC\ClientReports\Sunshine' }   # env: tests
# "key=value | key=value" -> ordered table (a value never holds " | ": the client writes "/" instead)
function ConvertFrom-SunFacts([string]$s) {
  $h = [ordered]@{}
  foreach ($p in ($s -split ' \| ')) { $i = $p.IndexOf('='); if ($i -gt 0) { $h[$p.Substring(0, $i).Trim()] = $p.Substring($i + 1).Trim() } }
  $h
}
# one report -> its head, the streams (SESSION lines), the lines outside streams, which Sunshine, screens now, device problems.
# Reads up to the long Sunshine log part (the client writes it last) and keeps the result: a report never changes once written
# (the console reads every report of 48 h on each visit of its client PCs page).
if (-not (Test-Path variable:script:SunRepCache)) { $script:SunRepCache = @{} }
function Read-SunshineReport([string]$file) {
  $fi = Get-Item -LiteralPath $file; $ck = "$file|$($fi.LastWriteTimeUtc.Ticks)"
  if ($script:SunRepCache.ContainsKey($ck)) { return $script:SunRepCache[$ck] }
  $r = [ordered]@{ file = $file; ip = ((Split-Path -Leaf $file) -split '-')[0]; pc = ''; phase = ''; now = ''; at = $fi.LastWriteTime
    sessions = @(); outside = $null; sunshine = ''; screens = @(); problems = @(); errors = @() }
  $sec = ''
  $sr = New-Object IO.StreamReader($file, [Text.Encoding]::UTF8)
  try {
  while ($null -ne ($l = $sr.ReadLine())) {
    if (-not $r.pc -and $l -match 'report\s+(\S+)\s+phase=(\S+)\s+now=(\S+ \S+)') { $r.pc = $Matches[1]; $r.phase = $Matches[2]; $r.now = $Matches[3]; continue }
    if ($l -match '^===== (.+)$') { $sec = $Matches[1]; if ($sec -like 'Sunshine log lines*') { break }; continue }
    if ($l -match '^SESSION n=\d+ \| (.*)$') { $r.sessions += , (ConvertFrom-SunFacts $Matches[1]); continue }
    if ($l -match '^OUTSIDE lines=(\d+) \| (.*)$') { $r.outside = ConvertFrom-SunFacts $Matches[2]; $r.outside['lines'] = $Matches[1]; continue }
    if ($sec -like 'Sunshine on this PC*' -and $l -match '^\* (.+)$') { $r.sunshine = $Matches[1]; continue }
    if ($sec -like 'Screens / GPUs now*' -and $l -match '^(GPU|monitor) ') { if ($l -notmatch '^monitor connection') { $r.screens += $l } ; continue }
    if ($sec -like 'Errors and warnings*' -and $l -match '\]:\s*(Error|Fatal):') { $r.errors += $l; continue }
    # 9 Dec 2026: problem 22 = switched off on purpose (the MTT VDD that the ZakoVDD apps turn off, onboard audio off in the
    # image) - every "device problem" on 30 PCs over 48 h was one of these, so they are not counted
    if ($sec -like 'Devices and drivers*' -and $l -match '\| problem ([1-9]\d*)' -and $Matches[1] -ne '22') { $r.problems += $l; continue }
  }
  } finally { $sr.Dispose() }
  if ($script:SunRepCache.Count -gt 5000) { $script:SunRepCache.Clear() }
  $o = [pscustomobject]$r; $script:SunRepCache[$ck] = $o; $o
}
# every report of the last $Hours, newest first (optionally one PC: name like KORI12 or its IP)
function Get-SunshineReports([int]$Hours = 24, [string]$Pc = '') {
  $d = Get-SunshineReportDir; if (-not (Test-Path -LiteralPath $d)) { return @() }
  $since = (Get-Date).AddHours(-$Hours)
  @(Get-ChildItem -LiteralPath $d -Filter '*.txt' -File | Where-Object { $_.Name -match '^\d+\.\d+\.\d+\.\d+-[\d\-]+\.txt$' -and $_.LastWriteTime -ge $since } | Sort-Object LastWriteTime -Descending |
    ForEach-Object { Read-SunshineReport $_.FullName } | Where-Object { -not $Pc -or $_.pc -ieq $Pc -or $_.ip -eq $Pc })
}
# the streams of these reports, once each (a stream is in its session report, its end report and the next boot's):
# the newest report's copy wins (the end report knows the most)
function Get-SunshineStreams($reports) {
  $seen = @{}; $out = @()
  foreach ($r in $reports) {
    foreach ($s in $r.sessions) {
      $k = "$($r.pc)|$($s.start)"; if (-not $s.start -or $seen[$k]) { continue }; $seen[$k] = 1
      $out += [pscustomobject]@{ pc = $r.pc; ip = $r.ip; start = $s.start; end = $s.end; app = $s.app; display = $s.display; client = (@($s.client_res, $s.client_fps) | Where-Object { $_ }) -join ' @ '
        desktop = $s.desktop; capture = $s.capture; gpu = $s.gpu; encoder = $s.encoder; vdd = $s.vdd; errors = [int]$s.errors; warnings = [int]$s.warnings; last_error = $s.last_error; report = $r.file }
    }
  }
  @($out | Sort-Object start -Descending)
}
# one row per PC for the console / the summary: its last stream, how many with errors, device problems, which Sunshine
function Get-SunshinePcSummary([int]$Hours = 24) {
  $reps = @(Get-SunshineReports $Hours)
  foreach ($g in @($reps | Group-Object pc)) {
    $last = $g.Group[0]; $st = @(Get-SunshineStreams $g.Group)
    # 9 Dec 2026: reports written before the client learnt $SunBenign still count those harmless lines - a stream / the outside
    # part whose LAST error is one of them is not counted here either
    # (outside a stream the ZakoVDD retry comes just before the stream starts - the stream itself shows a software fallback)
    $outErr = @($g.Group | Where-Object { $_.outside -and [int]$_.outside.errors -gt 0 -and "$($_.outside.last_error)" -notmatch $SunBenignMaster -and "$($_.outside.last_error)" -notmatch $SunMinorMaster -and "$($_.outside.last_error)" -notmatch $SunVddRetryMaster } | Select-Object -First 1)
    $bad = @($st | Where-Object { Test-SunStreamBad $_ })
    $minor = @($st | Where-Object { $_.errors -gt 0 -and "$($_.last_error)" -match $SunMinorMaster }).Count
    [pscustomobject]@{ pc = $g.Name; ip = $last.ip; reportAt = $last.at; phase = $last.phase; sunshine = $last.sunshine
      streams = $st.Count; streamsWithErrors = $bad.Count
      lastStreamError = "$(@($bad | Select-Object -First 1 | ForEach-Object { $_.last_error }))"; streamsResNotSet = $minor
      displays = (@($st | ForEach-Object { $_.display -split ' > ' } | Where-Object { $_ } | Select-Object -Unique) -join ', ')
      lastStream = $(if ($st.Count) { $st[0] } else { $null })
      outsideError = $(if ($outErr.Count) { $outErr[0].outside.last_error } else { '' })
      screens = @($last.screens); problems = @($last.problems) }
  }
}
