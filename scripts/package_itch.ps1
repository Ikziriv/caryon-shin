# Exports a clean single-threaded WebGL 2.0 release build and zips build/web/
# into build/kenta-sunny-neighborhood-web.zip ready for direct upload to itch.io.
param(
    [string]$GodotExe = "C:\Users\user\Documents\Godot\Godot_v4.8-stable_win64_console.exe"
)

$ErrorActionPreference = "Stop"
$ProjectRoot = Split-Path -Parent $PSScriptRoot
$WebDir = Join-Path $ProjectRoot "build\web"
$ZipPath = Join-Path $ProjectRoot "build\kenta-sunny-neighborhood-web.zip"

if (Test-Path $WebDir) { Remove-Item -Recurse -Force $WebDir }
New-Item -ItemType Directory -Force $WebDir | Out-Null
if (Test-Path $ZipPath) { Remove-Item -Force $ZipPath }

& $GodotExe --headless --path $ProjectRoot --export-release "Web" "build/web/index.html"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

python -c "import os, zipfile; src=r'$WebDir'; dst=r'$ZipPath'; zf=zipfile.ZipFile(dst, 'w', zipfile.ZIP_DEFLATED, compresslevel=6); [zf.write(os.path.join(src, f), f) for f in sorted(os.listdir(src)) if os.path.isfile(os.path.join(src, f))]; zf.close()"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
$sizeMB = [math]::Round((Get-Item $ZipPath).Length / 1MB, 2)
Write-Host "itch.io package ready: $ZipPath ($sizeMB MB)" -ForegroundColor Green
