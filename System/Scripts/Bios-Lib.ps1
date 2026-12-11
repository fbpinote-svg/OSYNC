# Bios-Lib.ps1 - MASTER: is each client PC's motherboard BIOS new enough for Riot Vanguard (VALORANT / LoL)? (10 Dec 2026)
# Why: VALORANT stopped starting on many PCs, mostly with high-rank accounts. Riot Vanguard shows "VAN:RESTRICTION" and asks
# for a motherboard BIOS update: some ASUS / Gigabyte / MSI / ASRock boards said pre-boot DMA protection was on while the IOMMU
# was not ready yet (CVE-2025-11901 ASUS, CVE-2025-14302 Gigabyte, CVE-2025-14303 MSI, CVE-2025-14304 ASRock).
# Data:
#   - each client sends its board, BIOS, Kernel DMA Protection, VBS, Secure Boot, TPM in its boot report
#     (Client-OslinkReport.ps1, section "BIOS / Vanguard requirements")
#   - Settings\bios-min.csv: per board model the first BIOS version with the fix (min), the newest one (latest), the source
# Used by Console-Server.ps1 (/api/bios, Manager page "BIOS") and Tool-BiosCheck.ps1 (the same table in a window).

$BiosMinFile = Join-Path $SettingsDir 'bios-min.csv'
$BiosReportDir = Join-Path $env:ProgramData 'OSYNC\ClientReports'
if ($env:OSYNC_BIOS_REPORTS) { $BiosReportDir = $env:OSYNC_BIOS_REPORTS }   # tests (made-up reports)

function Get-BiosMinRows {
  if (-not (Test-Path -LiteralPath $BiosMinFile)) { return @() }
  @(Get-Content -LiteralPath $BiosMinFile -Encoding UTF8 | Where-Object { $_ -notmatch '^\s*#' -and $_.Trim() } | ConvertFrom-Csv)
}
function Get-BiosVendor([string]$maker) {
  switch -Regex ($maker) { 'ASUS' { 'ASUS' } 'Micro-Star|MSI' { 'MSI' } 'Gigabyte' { 'Gigabyte' } 'ASRock' { 'ASRock' } default { '' } }
}
function Get-BoardKey([string]$s) { ($s -replace '\s+', ' ').Trim().ToUpperInvariant() }

# A BIOS version as a list of numbers, or $null when it does not look like this vendor's scheme.
#   ASUS     1806                      -> 1806
#   ASRock   L1.63 / P10.60 / 20.02    -> 1,63 / 10,60 / 20,2   (letters in front are the release type, not the order)
#   Gigabyte F67 / F68d / F68          -> 67,27 / 68,4 / 68,27  (a letter = a beta BEFORE the plain number: F68b < F68d < F68 < F69a)
#   MSI      1.F0 / A.60 / I.50        -> each character counts 0-9 then A-Z (file 7D46v1F = "1.F0"); a different first
#            letter is a different board branch (DDR4 / DDR5) - not comparable
function ConvertTo-BiosKey([string]$vendor, [string]$v) {
  $v = "$v".Trim()
  switch ($vendor) {
    'ASUS' { if ($v -match '^\d+$') { return , @([int]$v) } }
    'ASRock' { if ($v -match '^[A-Za-z]*(\d+)\.(\d+)$') { return , @([int]$Matches[1], [int]$Matches[2]) } }
    'Gigabyte' { if ($v -match '^F(\d+)([a-z]?)$') { $l = if ($Matches[2]) { [int][char]$Matches[2] - 96 } else { 27 }; return , @([int]$Matches[1], $l) } }
    'MSI' {
      $s = ($v -replace '\.', '').ToUpperInvariant()
      if ($s -match '^[0-9A-Z]+$') { return , @($s.ToCharArray() | ForEach-Object { if ($_ -le '9') { [int][string]$_ } else { 10 + [int][char]$_ - 65 } }) }
    }
  }
  $null
}
# -1 / 0 / 1, or $null = cannot tell
function Compare-BiosVersion([string]$vendor, [string]$a, [string]$b) {
  $x = ConvertTo-BiosKey $vendor $a; $y = ConvertTo-BiosKey $vendor $b
  if ($null -eq $x -or $null -eq $y) { return $null }
  if ($vendor -eq 'MSI' -and $x[0] -ge 10 -and $y[0] -ge 10 -and $x[0] -ne $y[0]) { return $null }   # other branch letter
  $n = [Math]::Max($x.Count, $y.Count)
  for ($i = 0; $i -lt $n; $i++) {
    $p = if ($i -lt $x.Count) { $x[$i] } else { 0 }; $q = if ($i -lt $y.Count) { $y[$i] } else { 0 }
    if ($p -lt $q) { return -1 }; if ($p -gt $q) { return 1 }
  }
  0
}

# the newest report of each PC that has the section, as one object per PC
function Get-BiosReports {
  if (-not (Test-Path -LiteralPath $BiosReportDir)) { return @() }
  $all = Get-ChildItem -LiteralPath $BiosReportDir -Filter '*.txt' -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^\d+\.\d+\.\d+\.\d+-[\d\-]+\.txt$' }
  @(foreach ($g in ($all | Group-Object { ($_.Name -split '-')[0] })) {
    foreach ($f in @($g.Group | Sort-Object LastWriteTime -Descending | Select-Object -First 10)) {
      $lines = @(Get-Content -LiteralPath $f.FullName -Encoding UTF8)
      $i = [array]::FindIndex([string[]]$lines, [Predicate[string]]{ param($x) $x -like '===== BIOS / Vanguard requirements*' })
      if ($i -lt 0) { continue }
      $kv = @{}
      for ($k = $i + 1; $k -lt $lines.Count -and $lines[$k] -notmatch '^=====' -and $lines[$k].Trim(); $k++) { if ($lines[$k] -match '^([a-z][a-z /]*?):\s*(.*)$') { $kv[$Matches[1]] = $Matches[2].Trim() } }
      $pc = if ("$($lines[0])" -match 'report\s+(\S+)') { $Matches[1] } else { '' }
      $bd = @("$($kv['board'])" -split '\s*\|\s*'); $bi = @("$($kv['bios'])" -split '\s*\|\s*'); $sy = @("$($kv['system'])" -split '\s*\|\s*')
      [pscustomobject]@{ ip = $g.Name; pc = $pc; at = $f.LastWriteTime; maker = $bd[0]; board = $(if ($bd.Count -gt 1) { $bd[1] } else { '' })
        system = $(if ($sy.Count -gt 1) { $sy[1] } else { '' }); systemMaker = $sy[0]; bios = $bi[0]; biosDate = $(if ($bi.Count -gt 1) { $bi[1] } else { '' })
        cpu = "$($kv['cpu'])"; dma = "$($kv['kernel dma protection'])"; vbs = "$($kv['vbs'])"; secureBoot = "$($kv['secure boot'])"; tpm = "$($kv['tpm'])"
        virt = "$($kv['virtualization'])"; windows = "$($kv['windows'])" }
      break
    }
  })
}

# status per PC: update (BIOS older than the fix) / ok / notAffected / unknown (no row for this board, or no min yet)
function Get-BiosStatus {
  $rows = Get-BiosMinRows
  @(foreach ($r in (Get-BiosReports | Sort-Object pc)) {
    $vendor = Get-BiosVendor $r.maker; if (-not $vendor) { $vendor = Get-BiosVendor $r.systemMaker }
    $key = Get-BoardKey $r.board
    $same = { param($x) (Get-BoardKey $x.board) -eq $key -or ($x.board -match '\*' -and $key -like (Get-BoardKey $x.board)) }
    $row = $rows | Where-Object { (Get-BiosVendor $_.vendor) -eq $vendor -and (& $same $_) } | Select-Object -First 1
    # 10 Dec 2026: KORI07's board has no maker in its SMBIOS ("B450M AORUS ELITE" only) - one row with that board name is enough
    if (-not $vendor) { $only = @($rows | Where-Object { & $same $_ }); if ($only.Count -eq 1) { $row = $only[0]; $vendor = Get-BiosVendor $row.vendor } }
    $state = 'unknown'; $why = ''
    if (-not $vendor) { $why = 'ยี่ห้อนี้ไม่อยู่ในประกาศ 4 ยี่ห้อ (ASUS / Gigabyte / MSI / ASRock)' }
    elseif (-not $row) { $why = 'ยังไม่มีรุ่นนี้ในตาราง Settings\bios-min.csv' }
    elseif ("$($row.min)" -eq '-') { $state = 'notAffected'; $why = "$($row.note)" }
    elseif (-not "$($row.min)") { $why = "ผู้ผลิตยังไม่บอกเวอร์ชันที่แก้ $($row.note)".Trim() }
    else {
      $c = Compare-BiosVersion $vendor $r.bios $row.min
      if ($null -eq $c) { $why = "เทียบ $($r.bios) กับ $($row.min) ไม่ได้ (คนละสาย BIOS?)" }
      elseif ($c -lt 0) { $state = 'update'; $why = "ต้องเป็น $($row.min) ขึ้นไป" }
      else { $state = 'ok' }
    }
    [pscustomobject]@{ ip = $r.ip; pc = $r.pc; at = $r.at.ToString('yyyy-MM-dd HH:mm'); vendor = $vendor; maker = $r.maker; board = $r.board; system = $r.system
      bios = $r.bios; biosDate = $r.biosDate; min = $(if ($row) { "$($row.min)" } else { '' }); latest = $(if ($row) { "$($row.latest)" } else { '' })
      source = $(if ($row) { "$($row.source)" } else { '' }); state = $state; why = $why
      dma = $r.dma; secureBoot = $r.secureBoot; tpm = $r.tpm; vbs = $r.vbs; virt = $r.virt; windows = $r.windows; cpu = $r.cpu
      # 10 Dec 2026: the other things Vanguard checks (support.riotgames.com "VAN: RESTRICTION" pages). Riot checks that IOMMU is
      # on - best sign from Windows: VBS lists "DMA protection" (3) as available. Memory integrity = VBS service 2 running.
      iommu = $(if ($r.vbs -match 'available ([\d,]*)') { if (@($Matches[1] -split ',') -contains '3') { 'on' } else { 'off' } } else { '' })
      hvci = $(if ($r.vbs -match 'running ([\d,]*)') { if (@($Matches[1] -split ',') -contains '2') { 'on' } else { 'off' } } else { '' })
      ftpm = $(if ($r.tpm -match 'maker (\S+)') { if ($Matches[1] -match '^(INTC|AMD)$') { 'firmware' } else { "chip $($Matches[1])" } } else { '' })
      build = $(if ($r.windows -match 'build (\d+)') { [int]$Matches[1] } else { 0 }) }
  })
}
