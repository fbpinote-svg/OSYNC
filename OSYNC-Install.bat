@echo off
rem OSYNC-Install.bat - ONE CLICK: downloads the newest OSYNC (OSYNC.zip of the latest CCU Manager release on
rem github.com/fbpinote-svg/ccu-manager-releases) and starts its Easy Install. It only runs install.ps1 of that release.
rem Link of this file: https://github.com/fbpinote-svg/ccu-manager-releases/releases/latest/download/OSYNC-Install.bat
set "PSModulePath="
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "$ProgressPreference = 'SilentlyContinue'; [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12; $f = Join-Path $env:TEMP 'OSYNC-install.ps1'; Invoke-WebRequest -UseBasicParsing -Uri 'https://github.com/fbpinote-svg/ccu-manager-releases/releases/latest/download/install.ps1' -OutFile $f; & $f"
pause
