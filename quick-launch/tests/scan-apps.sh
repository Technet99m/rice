#!/usr/bin/env bash
# Run the real scanner against a fake XDG tree.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -r "$tmp"' EXIT
mkdir -p "$tmp"/{home,sys/nested,config,bin,real}/ "$tmp"/{home,sys}/applications "$tmp/sys/applications/sub dir"

entry() { printf '[Desktop Entry]\nName=%s\nExec=x\n%s\n' "$2" "${3:-}" > "$1"; }
entry "$tmp/home/applications/a.desktop" "User A"
entry "$tmp/sys/applications/a.desktop" "System A" "TryExec=present"
entry "$tmp/sys/applications/sub dir/b.desktop" "Nested" "TryExec = absent"
entry "$tmp/real/linked.desktop" "Linked"
ln -s "$tmp/real/linked.desktop" "$tmp/sys/applications/linked.desktop"
: > "$tmp/home/applications/empty.desktop"
echo "not an app" > "$tmp/sys/applications/mimeinfo.cache"
echo "kitty.desktop" > "$tmp/config/xdg-terminals.list"
printf '#!/bin/sh\n' > "$tmp/bin/present"
chmod +x "$tmp/bin/present"

actual=$(XDG_DATA_HOME="$tmp/home" XDG_DATA_DIRS="$tmp/sys/:$tmp/missing:$tmp/home:$tmp/sys" \
    XDG_CONFIG_HOME="$tmp/config" XDG_CONFIG_DIRS="$tmp/none" PATH="$tmp/bin:$PATH" \
    scripts/scan-apps.sh | tr '\036\037' '\n|' | grep -vE '^(TryExec|Name|Exec|$)')

expected='Xkitty.desktop
Tpresent
Fa.desktop|[Desktop Entry]
Fempty.desktop|
Fa.desktop|[Desktop Entry]
Flinked.desktop|[Desktop Entry]
Fsub dir.b.desktop|[Desktop Entry]'

diff <(echo "$expected") <(echo "$actual") && echo "scan-apps: ok"
