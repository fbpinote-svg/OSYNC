# install.ps1 - one-click install of OSYNC on a new master PC. Downloads the newest OSYNC (OSYNC.zip of the latest
# CCU Manager release on github.com/fbpinote-svg/ccu-manager-releases), unpacks it into %TEMP% and starts its Easy
# Install (EASY-INSTALL.bat -> System\Scripts\Setup-Install.ps1), which checks the PC, asks where OSYNC goes
# (Enter = suggestion) and copies it there.
#   a click:       https://github.com/fbpinote-svg/ccu-manager-releases/releases/latest/download/OSYNC-Install.bat
#   PowerShell:    irm https://raw.githubusercontent.com/fbpinote-svg/OSYNC/main/install.ps1 | iex
# Since 13 Dec 2026 the source of OSYNC is the CCU Manager project; github.com/fbpinote-svg/OSYNC keeps only this
# installer (its old main branch is the 11 Dec 2026 version).
# Nothing of a shop is in the download (no logins, no third-party programs; the settings of the shop it was made in
# are reset for this PC by the Easy Install). Guide: System\Docs\00-EASY-INSTALL.md
# Optional environment values: OSYNC_ZIP_URL = other OSYNC.zip to install, OSYNC_INSTALL_TEST=1 = download + check only.
& {
  $ErrorActionPreference = 'Stop'
  $ProgressPreference = 'SilentlyContinue'    # PowerShell 5.1 downloads very slowly while it draws a progress bar
  $url  = if ($env:OSYNC_ZIP_URL) { $env:OSYNC_ZIP_URL } else { 'https://github.com/fbpinote-svg/ccu-manager-releases/releases/latest/download/OSYNC.zip' }
  $test = $env:OSYNC_INSTALL_TEST -eq '1'
  try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    Write-Host 'OSYNC one-click install (from the latest CCU Manager release)' -ForegroundColor Cyan
    $work = Join-Path $env:TEMP ('OSYNC-Install-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
    New-Item -ItemType Directory -Force -Path $work | Out-Null
    $zip = Join-Path $work 'osync.zip'
    Write-Host "1/3 downloading $url"
    Invoke-WebRequest -Uri $url -OutFile $zip -UseBasicParsing
    Write-Host ('2/3 unpacking {0:N1} MB into {1}' -f ((Get-Item -LiteralPath $zip).Length / 1MB), $work)
    Expand-Archive -LiteralPath $zip -DestinationPath $work -Force
    Remove-Item -LiteralPath $zip -Force
    $src = Get-ChildItem -LiteralPath $work -Directory | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'EASY-INSTALL.bat') } | Select-Object -First 1
    if (-not $src -or -not (Test-Path -LiteralPath (Join-Path $src.FullName 'System\Scripts\Setup-Install.ps1'))) { throw 'the download has no EASY-INSTALL.bat or System\Scripts\Setup-Install.ps1' }
    $ver = Join-Path $src.FullName 'OSYNC-VERSION.txt'
    if (Test-Path -LiteralPath $ver) { Get-Content -LiteralPath $ver | Select-Object -First 2 | ForEach-Object { Write-Host "    $_" } }
    Get-ChildItem -LiteralPath $src.FullName -Recurse -File | Unblock-File -ErrorAction SilentlyContinue
    if ($test) { Write-Host "TEST ONLY: download OK -> $($src.FullName) (nothing installed)" -ForegroundColor Green; return }

    # the game menu is built from its source in the first-time setup: that needs Node.js LTS
    if (-not (Get-Command node -ErrorAction SilentlyContinue)) {
      Write-Host 'Node.js LTS is missing - the first-time setup needs it to build the game menu.' -ForegroundColor Yellow
      if ((Get-Command winget -ErrorAction SilentlyContinue) -and ((Read-Host 'Install Node.js LTS now with winget? [Y/n]') -notmatch '^[Nn]')) {
        winget install --id OpenJS.NodeJS.LTS -e
        $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
      } else { Write-Host 'Install Node.js LTS from https://nodejs.org before the first-time setup.' -ForegroundColor Yellow }
    }
    Write-Host '3/3 starting the Easy Install (Enter = the suggested answer)'
    & (Join-Path $src.FullName 'EASY-INSTALL.bat')
    Write-Host "`nDone. The download folder can be deleted: $work"
  } catch {
    Write-Host "OSYNC install stopped: $($_.Exception.Message)" -ForegroundColor Red
  }
}
