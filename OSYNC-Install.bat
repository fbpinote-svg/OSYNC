@echo off
rem OSYNC-Install.bat - ONE CLICK: runs install.ps1 of github.com/fbpinote-svg/OSYNC, which downloads the newest OSYNC
rem (folder OSYNC\ inside CCU-Manager-<version>.zip of the latest release on github.com/fbpinote-svg/ccu-manager-releases)
rem and starts its Easy Install. The same file is in that zip, where it uses the OSYNC.zip next to it instead.
set "PSModulePath="
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "$ProgressPreference = 'SilentlyContinue'; [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12; $f = Join-Path $env:TEMP 'OSYNC-install.ps1'; Invoke-WebRequest -UseBasicParsing -Uri 'https://raw.githubusercontent.com/fbpinote-svg/OSYNC/main/install.ps1' -OutFile $f; & $f"
pause
