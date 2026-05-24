# Build QGroundControl for Linux using Docker (Ubuntu 20.04 + Qt 5.15.2)
# Usage:
#   .\deploy\build-linux-docker.ps1
#   .\deploy\build-linux-docker.ps1 -Clean
# Output: build-linux\staging\QGroundControl
# Docker Desktop -> Settings -> Resources -> Memory >= 12GB recommended

param(
    [switch]$Clean
)

$ErrorActionPreference = "Stop"
$Root = Split-Path $PSScriptRoot -Parent
if (-not (Test-Path "$Root\qgroundcontrol.pro")) {
    $Root = "d:\kx\qgc"
}

$ImageName = "qgc-linux-build"
$BuildDir = Join-Path $Root "build-linux"
$BuildScript = "$Root\deploy\docker\build-in-container.sh"

Write-Host "Source: $Root"
Write-Host "Build:  $BuildDir"

docker ps | Out-Null
if ($LASTEXITCODE -ne 0) {
    Write-Error "Docker is not running. Start Docker Desktop first."
}

if (-not (docker images -q $ImageName)) {
    Write-Host "Building Docker image (first time: 15-30 min)..."
    docker build -f "$Root\deploy\docker\Dockerfile-build-linux" -t $ImageName $Root
    if ($LASTEXITCODE -ne 0) { exit 1 }
}

New-Item -ItemType Directory -Force -Path $BuildDir | Out-Null

if ($Clean -and (Test-Path $BuildDir)) {
    Write-Host "Cleaning build directory..."
    Remove-Item -Recurse -Force $BuildDir
    New-Item -ItemType Directory -Force -Path $BuildDir | Out-Null
}

Write-Host "Compiling QGroundControl (no LTO, make -j2)..."

docker run --rm -u root `
    -v "${Root}:/project/source" `
    -v "${BuildDir}:/project/build" `
    -w /project/build `
    $ImageName `
    bash -lc "sed -i 's/\r$//' /project/source/deploy/docker/build-in-container.sh && bash /project/source/deploy/docker/build-in-container.sh"

if ($LASTEXITCODE -ne 0) {
    Write-Host ""
    Write-Host "Build failed. If you see Killed or empty .o files, increase Docker memory and run:"
    Write-Host "  .\deploy\build-linux-docker.ps1 -Clean"
    exit 1
}

Write-Host ""
Write-Host "Done. Linux binary:"
Write-Host "  $BuildDir\staging\QGroundControl"
