#!/usr/bin/env bash
# Trigger a wifi rescan then return updated network list.
# Output: same JSON as list-wifi.sh
# Callable from terminal: bash scan-wifi.sh

nmcli dev wifi rescan 2>/dev/null
exec bash "$(dirname "$(realpath "$0")")/list-wifi.sh"
