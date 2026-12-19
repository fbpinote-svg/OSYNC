# install.ps1 - one-click install of OSYNC on a new master PC. Takes OSYNC.zip from next to this file (folder OSYNC\
# of the unpacked CCU-Manager-<version>.zip), else downloads the newest one: since 1.3.38 it sits INSIDE
# CCU-Manager-<version>.zip of the latest release on github.com/fbpinote-svg/ccu-manager-releases (folder OSYNC\);
# older releases had OSYNC.zip as a file of its own. Unpacks it into %TEMP% and starts its Easy Install
# (EASY-INSTALL.bat -> System\Scripts\Setup-Install.ps1), which checks the PC, asks where OSYNC goes
# (Enter = suggestion) and copies it there.
#   a click:       OSYNC\OSYNC-Install.bat inside CCU-Manager-<version>.zip (the release page)
#   PowerShell:    irm https://raw.githubusercontent.com/fbpinote-svg/OSYNC/main/install.ps1 | iex
# Since 13 Dec 2026 the source of OSYNC is the CCU Manager project; github.com/fbpinote-svg/OSYNC keeps only this
# installer (its old main branch is the 11 Dec 2026 version).
# Nothing of a shop is in the download (no logins, no third-party programs; the settings of the shop it was made in
# are reset for this PC by the Easy Install). Guide: System\Docs\00-EASY-INSTALL.md
# Optional environment values: OSYNC_ZIP_URL = other OSYNC.zip to install, OSYNC_INSTALL_TEST=1 = download + check only.
& {
  $ErrorActionPreference = 'Stop'
  $ProgressPreference = 'SilentlyContinue'    # PowerShell 5.1 downloads very slowly while it draws a progress bar
  $url  = $env:OSYNC_ZIP_URL
  $here = if ($PSScriptRoot) { Join-Path $PSScriptRoot 'OSYNC.zip' } else { '' }
  $test = $env:OSYNC_INSTALL_TEST -eq '1'
  try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    Write-Host 'OSYNC one-click install (from the latest CCU Manager release)' -ForegroundColor Cyan
    $work = Join-Path $env:TEMP ('OSYNC-Install-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
    New-Item -ItemType Directory -Force -Path $work | Out-Null
    $zip = Join-Path $work 'osync.zip'
    if ($url) {
      Write-Host "1/3 downloading $url"
      Invoke-WebRequest -Uri $url -OutFile $zip -UseBasicParsing
    } elseif ($here -and (Test-Path -LiteralPath $here)) {
      Write-Host "1/3 using $here"
      Copy-Item -LiteralPath $here -Destination $zip
    } else {
      $rel = Invoke-RestMethod -UseBasicParsing -Uri 'https://api.github.com/repos/fbpinote-svg/ccu-manager-releases/releases/latest' -Headers @{ 'User-Agent' = 'OSYNC-Install'; 'Accept' = 'application/vnd.github+json' }
      $pkg = @($rel.assets | Where-Object { $_.name -match '^CCU-Manager-[0-9.]+\.zip$' })[0]
      $own = @($rel.assets | Where-Object { $_.name -eq 'OSYNC.zip' })[0]    # releases up to 1.3.37
      $a = if ($pkg) { $pkg } elseif ($own) { $own } else { throw "the latest release ($($rel.tag_name)) has no CCU-Manager-<version>.zip" }
      Write-Host "1/3 downloading $($a.name) of $($rel.tag_name) ($('{0:N1}' -f ($a.size / 1MB)) MB)"
      $dl = Join-Path $work $a.name
      Invoke-WebRequest -Uri $a.browser_download_url -OutFile $dl -UseBasicParsing
      if ("$($a.digest)" -match '^sha256:([0-9a-fA-F]{64})$' -and (Get-FileHash -LiteralPath $dl -Algorithm SHA256).Hash -ne $Matches[1].ToUpperInvariant()) { throw "$($a.name) does not match GitHub's sha256 (broken download)" }
      if ($a -eq $own) { Move-Item -LiteralPath $dl -Destination $zip }
      else {
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $z = [IO.Compression.ZipFile]::OpenRead($dl)
        try {
          $e = $z.GetEntry('OSYNC/OSYNC.zip')
          if (-not $e) { throw "$($a.name) has no OSYNC\OSYNC.zip" }
          [IO.Compression.ZipFileExtensions]::ExtractToFile($e, $zip, $true)
        } finally { $z.Dispose() }
        Remove-Item -LiteralPath $dl -Force
      }
    }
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
