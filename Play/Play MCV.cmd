@echo off
setlocal
cd /d "%~dp0"
if not exist "LocalData" mkdir "LocalData"
set "APPDATA=%~dp0LocalData"
set "LOCALAPPDATA=%~dp0LocalData"
set "TEMP=%~dp0LocalData"
set "TMP=%~dp0LocalData"
start "" "%~dp0MCV-City.exe"
