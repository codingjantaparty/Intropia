$ErrorActionPreference = 'Stop'
$game = Join-Path $PSScriptRoot 'Game'
$godot = Join-Path $PSScriptRoot 'Tools/Godot_v4.5.1-stable_win64_console.exe'
$temp = Join-Path $PSScriptRoot 'Temp'
$log = Join-Path $temp 'solid-check.log'
$previous = @{}
try {
    New-Item -ItemType Directory -Path $temp -Force | Out-Null
    foreach ($key in 'APPDATA', 'LOCALAPPDATA', 'TEMP', 'TMP') {
        $previous[$key] = [Environment]::GetEnvironmentVariable($key)
        [Environment]::SetEnvironmentVariable($key, $temp)
    }
    & $godot --headless --path $game --fixed-fps 60 --quit-after 60 --log-file $log res://perf/solid_check.tscn
    $status = $LASTEXITCODE
    $lines = Get-Content -LiteralPath $log
    if ($status -ne 0 -or ($lines -match 'ERROR:|WARNING:') -or -not ($lines -match '^PASS manual wall slide')) {
        throw "Vehicle check failed. See $log"
    }
} finally {
    foreach ($key in $previous.Keys) {
        [Environment]::SetEnvironmentVariable($key, $previous[$key])
    }
}
