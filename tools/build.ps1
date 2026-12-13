param([string]$Godot = "$PSScriptRoot\..\.tools\godot\Godot_v4.5.1-stable_win64_console.exe")
$ErrorActionPreference = 'Stop'
$project = [System.IO.Path]::GetFullPath("$PSScriptRoot\..")
New-Item -ItemType Directory -Force "$project\build" | Out-Null
& $Godot --headless --path $project --editor --import --quit
if ($LASTEXITCODE -ne 0) { throw 'Godot import failed' }
& $Godot --headless --path $project --script tools/engine_notices.gd
if ($LASTEXITCODE -ne 0) { throw 'Engine notices failed' }
& $Godot --headless --path $project --export-release 'Windows Desktop' "$project\build\PenetratorAfterlight.exe"
if ($LASTEXITCODE -ne 0) { throw 'Windows export failed' }
Copy-Item -LiteralPath "$project\README.md" -Destination "$project\build\README.md" -Force
Copy-Item -LiteralPath "$project\THIRD_PARTY.md" -Destination "$project\build\THIRD_PARTY.md" -Force
Compress-Archive -LiteralPath "$project\build\PenetratorAfterlight.exe", "$project\build\README.md", "$project\build\THIRD_PARTY.md", "$project\build\GODOT_COPYRIGHT.txt" -DestinationPath "$project\build\PenetratorAfterlight-Windows-x64.zip" -Force
