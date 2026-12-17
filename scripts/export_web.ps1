# Exports the Godot 4 HTML5/WebGL 2.0 build (single-threaded, gl_compatibility)
# and serves build/web/ locally so you can preview in Chrome.
param(
    [string]$GodotExe = "C:\Users\user\Documents\Godot\Godot_v4.8-stable_win64_console.exe",
    [int]$Port = 8060,
    [switch]$ExportOnly
)

$ErrorActionPreference = "Stop"
$ProjectRoot = Split-Path -Parent $PSScriptRoot
$OutDir = Join-Path $ProjectRoot "build\web"
New-Item -ItemType Directory -Force $OutDir | Out-Null

if (-not (Test-Path $GodotExe)) {
    Write-Error "Godot console binary not found at: $GodotExe. Pass -GodotExe '<path>'."
}

$TemplateDir = Join-Path $env:APPDATA "Godot\export_templates\4.8.stable"
if (-not (Test-Path (Join-Path $TemplateDir "web_nothreads_release.zip"))) {
    Write-Host ""
    Write-Host "Web export templates for Godot 4.8.stable are not installed yet." -ForegroundColor Yellow
    Write-Host "Fix: Open Godot_v4.8-stable_win64.exe -> Editor -> Manage Export Templates -> Download and Install." -ForegroundColor Cyan
    exit 1
}

Write-Host "Exporting WebGL 2.0 release build to $OutDir ..." -ForegroundColor Green
& $GodotExe --headless --path $ProjectRoot --export-release "Web" "build/web/index.html"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

if ($ExportOnly) {
    Write-Host "Export complete: $OutDir\index.html" -ForegroundColor Green
    exit 0
}

Write-Host "Serving http://localhost:$Port/ (Press Ctrl+C to stop)..." -ForegroundColor Cyan
Start-Process "http://localhost:$Port/"
python -m http.server $Port --directory $OutDir
