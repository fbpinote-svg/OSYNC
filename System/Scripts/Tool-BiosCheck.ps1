# Tool-BiosCheck.ps1 - MASTER: which client PCs need a motherboard BIOS update for Riot Vanguard (VALORANT "VAN:RESTRICTION")
# (10 Dec 2026). Reads the clients' boot reports + Settings\bios-min.csv (see Bios-Lib.ps1). The same table is on the Manager
# page, tab "BIOS".
#   Tool-BiosCheck.ps1              table of every PC that has sent a report with the BIOS section
#   Tool-BiosCheck.ps1 -Models      one line per board model (how many PCs, which BIOS they have, the minimum)
#   Tool-BiosCheck.ps1 -Csv <file>  also save the per-PC table as CSV (Excel)
param([switch]$Models, [string]$Csv = '')
. (Join-Path $PSScriptRoot 'Common.ps1')
. (Join-Path $PSScriptRoot 'Bios-Lib.ps1')

$list = @(Get-BiosStatus)
if (-not $list.Count) { Write-Host 'No client report has the BIOS section yet - it comes with each PC''s next boot (Client-OslinkReport.ps1).'; return }
$word = @{ update = 'UPDATE BIOS'; ok = 'ok'; notAffected = 'not affected'; unknown = 'check by hand' }
if ($Models) {
  $list | Group-Object vendor, board | Sort-Object Name | ForEach-Object {
    $g = $_.Group
    [pscustomobject]@{ Board = "$($g[0].vendor) $($g[0].board)"; PCs = $g.Count; BIOS = (($g | Group-Object bios | ForEach-Object { "$($_.Name) x$($_.Count)" }) -join ', ')
      Min = $g[0].min; Latest = $g[0].latest; NeedUpdate = @($g | Where-Object state -eq 'update').Count }
  } | Format-Table -AutoSize -Wrap
} else {
  $list | Select-Object pc, vendor, board, bios, biosDate, min, latest, @{ n = 'result'; e = { $word[$_.state] } }, dma, secureBoot, @{ n = 'report'; e = { $_.at } } | Format-Table -AutoSize -Wrap
}
$n = @($list | Where-Object state -eq 'update').Count; $u = @($list | Where-Object state -eq 'unknown').Count
Write-Host "$($list.Count) PCs: $n need a BIOS update, $u to check by hand. Minimums: $BiosMinFile"
if ($Csv) { $list | Export-Csv -LiteralPath $Csv -NoTypeInformation -Encoding UTF8; Write-Host "saved $Csv" }
