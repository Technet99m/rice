#!/usr/bin/env bash
# Apps use shared files through links, because Quickshell can't import from outside an
# app's folder. A copy in place of a link would miss later changes.
set -euo pipefail
cd "$(dirname "$0")/.."
for link in {mybar,quick-launch,quick-nm}/Theme.qml {quick-launch/lib,quick-nm}/ipv4.mjs; do
    shared="shared/$(basename "$link")"
    if [ ! -L "$link" ] || [ ! "$link" -ef "$shared" ]; then
        echo "$link is not a link to $shared"
        exit 1
    fi
done
echo "Link checks passed"
