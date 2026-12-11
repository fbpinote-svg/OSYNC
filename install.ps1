# install.ps1 - one-click install of OSYNC on a new master PC. Downloads the newest OSYNC from GitHub
# (fbpinote-svg/OSYNC, branch main), unpacks it into %TEMP% and starts its Easy Install (EASY-INSTALL.bat ->
# System\Scripts\Setup-Install.ps1), which checks the PC, asks where OSYNC goes (Enter = suggestion) and copies it there.
#   PowerShell:    irm https://raw.githubusercontent.com/fbpinote-svg/OSYNC/main/install.ps1 | iex
#   or a click:    https://github.com/fbpinote-svg/OSYNC/releases/latest/download/OSYNC-Install.bat (runs this file)
# Nothing of a shop is in the download (no settings, no logins, no third-party programs). Guide: System\Docs\00-EASY-INSTALL.md
# Optional environment values: OSYNC_BRANCH = branch to install (default main), OSYNC_INSTALL_TEST=1 = download + check only.
& {
  $ErrorActionPreference = 'Stop'
  $ProgressPreference = 'SilentlyContinue'    # PowerShell 5.1 downloads very slowly while it draws a progress bar
  $repo   = 'fbpinote-svg/OSYNC'
  $branch = if ($env:OSYNC_BRANCH) { $env:OSYNC_BRANCH } else { 'main' }
  $test   = $env:OSYNC_INSTALL_TEST -eq '1'
  try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    Write-Host "OSYNC one-click install - github.com/$repo ($branch)" -ForegroundColor Cyan
    $work = Join-Path $env:TEMP ('OSYNC-Install-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
    New-Item -ItemType Directory -Force -Path $work | Out-Null
    $zip = Join-Path $work 'osync.zip'
    $url = "https://github.com/$repo/archive/refs/heads/$branch.zip"
    Write-Host "1/3 downloading $url"
    Invoke-WebRequest -Uri $url -OutFile $zip -UseBasicParsing
    Write-Host ('2/3 unpacking {0:N1} MB into {1}' -f ((Get-Item -LiteralPath $zip).Length / 1MB), $work)
    Expand-Archive -LiteralPath $zip -DestinationPath $work -Force
    Remove-Item -LiteralPath $zip -Force
    $src = Get-ChildItem -LiteralPath $work -Directory | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'EASY-INSTALL.bat') } | Select-Object -First 1
    if (-not $src -or -not (Test-Path -LiteralPath (Join-Path $src.FullName 'System\Scripts\Setup-Install.ps1'))) { throw 'the download has no EASY-INSTALL.bat or System\Scripts\Setup-Install.ps1' }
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
