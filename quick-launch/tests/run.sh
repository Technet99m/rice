#!/usr/bin/env bash
# Run all tests. The JS modules are tested in Qt's own engine, which QML uses.
set -euo pipefail
cd "$(dirname "$0")"
./scan-apps.sh
./address.sh
QT_QPA_PLATFORM=offscreen "${QT_BIN:-/usr/lib/qt6/bin}/qmltestrunner" -input . "$@"
