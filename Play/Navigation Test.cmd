@echo off
setlocal
cd /d "%~dp0.."
set "APPDATA=%CD%\Temp"
set "LOCALAPPDATA=%APPDATA%"
set "TEMP=%APPDATA%"
set "TMP=%APPDATA%"
start "" "Tools\Godot_v4.5.1-stable_win64.exe" --path Game res://navigation/navigation_test.tscn

