@echo off
setlocal
cd /d "%~dp0"
if not exist "Temp" mkdir "Temp"
set "APPDATA=%CD%\Temp"
set "LOCALAPPDATA=%APPDATA%"
set "TEMP=%APPDATA%"
set "TMP=%APPDATA%"
set "GODOT=%CD%\Tools\Godot_v4.5.1-stable_win64_console.exe"
if not exist "%GODOT%" goto fail
echo Importing the local Godot project. The first import may take a minute.
"%GODOT%" --headless --path Game --import >"Temp\check-import.log" 2>&1
if errorlevel 1 goto fail
findstr /C:"ERROR:" /C:"WARNING:" "Temp\check-import.log" >nul
if not errorlevel 1 goto fail
echo Checking gameplay and player controls...
"%GODOT%" --headless --path Game --fixed-fps 60 --quit-after 60 --log-file "%TEMP%\check-game.log" -- verify
if errorlevel 1 goto fail
findstr /C:"ERROR:" /C:"WARNING:" "Temp\check-game.log" >nul
if not errorlevel 1 goto fail
findstr /C:"PASS: drive, brake, exit" "Temp\check-game.log" >nul
if errorlevel 1 goto fail
echo Checking structural vehicle damage...
"%GODOT%" --headless --path Game --fixed-fps 60 --quit-after 60 --log-file "%TEMP%\check-vehicle.log" res://perf/solid_check.tscn
if errorlevel 1 goto fail
findstr /C:"ERROR:" /C:"WARNING:" "Temp\check-vehicle.log" >nul
if not errorlevel 1 goto fail
findstr /C:"PASS manual wall slide" "Temp\check-vehicle.log" >nul
if errorlevel 1 goto fail
echo MCV gameplay and vehicle checks passed. Logs are in Temp.
if /i not "%~1"=="quiet" pause
exit /b 0

:fail
echo Check incomplete. See the check logs in Temp and confirm the whole ZIP was extracted.
if /i not "%~1"=="quiet" pause
exit /b 1

