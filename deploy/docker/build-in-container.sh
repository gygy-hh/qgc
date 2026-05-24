#!/usr/bin/env bash
set -euo pipefail

fix_crlf() {
    for f in "$@"; do
        if [ -f "$f" ]; then
            sed -i 's/\r$//' "$f"
        fi
    done
}

fix_crlf /project/source/deploy/linux-fixup-rpaths.bash

# Remove empty object files left by OOM-killed compiles
find . -name '*.o' -empty -delete 2>/dev/null || true

qmake /project/source/qgroundcontrol.pro CONFIG+=release CONFIG-=ltcg

if grep -q '\-flto' Makefile 2>/dev/null; then
    echo "ERROR: LTO still enabled; add CONFIG -= ltcg to user_config.pri" >&2
    exit 1
fi

make -j2

cd staging
fix_crlf qgroundcontrol-start.sh
SEARCHDIR=./Qt RPATHDIR=./Qt/libs bash /project/source/deploy/linux-fixup-rpaths.bash
patchelf --set-rpath '$ORIGIN/Qt/libs' QGroundControl
chmod +x QGroundControl qgroundcontrol-start.sh

echo ""
echo "Build OK: $(pwd)/QGroundControl ($(du -h QGroundControl | cut -f1))"
