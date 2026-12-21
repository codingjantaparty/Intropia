$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$env:TEMP = "$PSScriptRoot\Temp"
$env:TMP = $env:TEMP
$env:APPDATA = $env:TEMP
$env:LOCALAPPDATA = $env:TEMP
$godot = "$PSScriptRoot\Tools\Godot_v4.5.1-stable_win64_console.exe"
& $godot --headless --path Game --import
if($LASTEXITCODE){throw 'Import failed'}
& $godot --headless --path Game --script res://stream/bake.gd
if($LASTEXITCODE){throw "City bake failed"}
& $godot --headless --path Game --script res://navigation/bake_walkways.gd
if($LASTEXITCODE){throw "Walkway bake failed"}
& $godot --headless --path Game --export-release Windows ../Play/MCV-City.exe
if($LASTEXITCODE){throw 'Export failed'}
