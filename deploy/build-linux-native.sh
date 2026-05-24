#!/usr/bin/env bash
# Native Linux build script (Ubuntu 20.04/22.04)
# Usage: ./deploy/build-linux-native.sh
set -e

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD="${ROOT}/build-linux"

echo "Source: ${ROOT}"
echo "Build:  ${BUILD}"

if ! command -v qmake >/dev/null 2>&1; then
    echo "qmake not found. Install Qt 5.15.2 and dev packages first:"
    echo "  sudo apt install build-essential pkg-config libgstreamer1.0-dev libgstreamer-plugins-base1.0-dev libsdl2-dev libssl-dev libudev-dev"
    echo "  pip3 install aqtinstall && aqt install-qt linux desktop 5.15.2 -O ~/Qt -m qtcharts"
    exit 1
fi

mkdir -p "${BUILD}"
cd "${BUILD}"
qmake "${ROOT}/qgroundcontrol.pro" CONFIG+=release
make -j"$(nproc)"

echo ""
echo "Done: ${BUILD}/staging/QGroundControl"
echo "Run: cd ${BUILD}/staging && ./QGroundControl"
