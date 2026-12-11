@echo off
rem OSYNC-Install.bat - ONE CLICK: downloads the newest OSYNC from GitHub (fbpinote-svg/OSYNC, branch main) and starts
rem its Easy Install. It only runs install.ps1 from the project, the same as typing this in PowerShell:
rem   irm https://raw.githubusercontent.com/fbpinote-svg/OSYNC/main/install.ps1 ^| iex
rem Link of this file: https://github.com/fbpinote-svg/OSYNC/releases/latest/download/OSYNC-Install.bat
set "PSModulePath="
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12; Invoke-Expression (Invoke-RestMethod -UseBasicParsing 'https://raw.githubusercontent.com/fbpinote-svg/OSYNC/main/install.ps1')"
pause
