#!/usr/bin/env bash
set -e

QT_VERSION="${QT_VERSION:-5.15.2}"
QT_PATH="${QT_PATH:-/opt/Qt}"
QT_HOST="${QT_HOST:-linux}"
QT_TARGET="${QT_TARGET:-desktop}"
QT_MODULES="${QT_MODULES:-qtcharts}"

pip3 install --no-cache-dir aqtinstall
aqt install-qt "${QT_HOST}" "${QT_TARGET}" "${QT_VERSION}" -O "${QT_PATH}" -m ${QT_MODULES}
echo "Qt installed to ${QT_PATH}/${QT_VERSION}"
