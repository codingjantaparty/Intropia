@echo off
setlocal
cd /d "%~dp0"
if not exist "LocalData\ClubNova" mkdir "LocalData\ClubNova"
set "APPDATA=%~dp0LocalData\ClubNova"
set "LOCALAPPDATA=%APPDATA%"
set "TEMP=%APPDATA%"
set "TMP=%APPDATA%"
start "" "%~dp0Intropia.exe" -- solo club-base
