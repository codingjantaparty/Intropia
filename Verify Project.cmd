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
echo Checking Dublin spawns, collision, river crossings and streaming...
"%GODOT%" --headless --path Game --quit-after 1200 --log-file "%TEMP%\check-dublin.log" res://perf/dublin_check.tscn
if errorlevel 1 goto fail
findstr /C:"ERROR:" /C:"WARNING:" "Temp\check-dublin.log" >nul
if not errorlevel 1 goto fail
findstr /C:"PASS Dublin street streaming and distant warps" "Temp\check-dublin.log" >nul
if errorlevel 1 goto fail
echo Checking structural vehicle damage...
"%GODOT%" --headless --path Game --fixed-fps 60 --quit-after 60 --log-file "%TEMP%\check-vehicle.log" res://perf/solid_check.tscn
if errorlevel 1 goto fail
findstr /C:"ERROR:" /C:"WARNING:" "Temp\check-vehicle.log" >nul
if not errorlevel 1 goto fail
findstr /C:"PASS manual wall slide" "Temp\check-vehicle.log" >nul
if errorlevel 1 goto fail
echo Checking the multiplayer room and network messages...
"%GODOT%" --headless --path Game --quit-after 3500 --log-file "%TEMP%\check-room.log" res://perf/room_check.tscn
if errorlevel 1 goto fail
findstr /C:"ERROR:" /C:"WARNING:" "Temp\check-room.log" >nul
if not errorlevel 1 goto fail
findstr /C:"Room verification failures 0" "Temp\check-room.log" >nul
if errorlevel 1 goto fail
echo Checking social interactions and passenger seats...
"%GODOT%" --headless --path Game --quit-after 3500 --log-file "%TEMP%\check-social.log" res://perf/social_check.tscn
if errorlevel 1 goto fail
findstr /C:"ERROR:" /C:"WARNING:" "Temp\check-social.log" >nul
if not errorlevel 1 goto fail
findstr /C:"Social verification failures 0" "Temp\check-social.log" >nul
if errorlevel 1 goto fail
echo Checking voice chat and party groups...
"%GODOT%" --headless --path Game --quit-after 3500 --log-file "%TEMP%\check-voice.log" res://perf/voice_check.tscn
if errorlevel 1 goto fail
findstr /C:"ERROR:" /C:"WARNING:" "Temp\check-voice.log" >nul
if not errorlevel 1 goto fail
findstr /C:"Voice verification failures 0" "Temp\check-voice.log" >nul
if errorlevel 1 goto fail
echo Checking safety, privacy, block, report and rules...
"%GODOT%" --headless --path Game --quit-after 3500 --log-file "%TEMP%\check-safety.log" res://perf/safety_check.tscn
if errorlevel 1 goto fail
findstr /C:"ERROR:" /C:"WARNING:" "Temp\check-safety.log" >nul
if not errorlevel 1 goto fail
findstr /C:"Safety verification failures 0" "Temp\check-safety.log" >nul
if errorlevel 1 goto fail
echo Intropia gameplay and vehicle checks passed. Multiplayer checks passed. Logs are in Temp.
if /i not "%~1"=="quiet" pause
exit /b 0

:fail
echo Check incomplete. See the check logs in Temp and confirm the whole ZIP was extracted.
if /i not "%~1"=="quiet" pause
exit /b 1

