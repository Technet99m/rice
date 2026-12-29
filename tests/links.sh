#!/usr/bin/env bash
# Apps use shared files through links, because Quickshell can't import from outside an
# app's folder. A copy in place of a link would miss later changes.
set -euo pipefail
cd "$(dirname "$0")/.."
for app in mybar quick-launch quick-nm; do
    if [ "$(readlink "$app/Theme.qml")" != ../shared/Theme.qml ]; then
        echo "$app/Theme.qml is not a link to ../shared/Theme.qml"
        exit 1
    fi
done
echo "Link checks passed"
