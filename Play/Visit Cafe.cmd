@echo off
setlocal
cd /d "%~dp0"
if not exist "LocalData\Cafe" mkdir "LocalData\Cafe"
set "APPDATA=%~dp0LocalData\Cafe"
set "LOCALAPPDATA=%APPDATA%"
set "TEMP=%APPDATA%"
set "TMP=%APPDATA%"
start "" "%~dp0Intropia.exe" -- solo cafe
