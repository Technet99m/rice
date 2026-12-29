#!/usr/bin/env bash
# Rename an nmcli connection profile.
# Usage: rename-connection.sh <current-name> <new-name>
# Output JSON: {"success":bool,"message":"..."}
# Callable from terminal: bash rename-connection.sh "Wired connection 1" "LAN"

old_name="$1"
new_name="$2"

if [ -z "$old_name" ] || [ -z "$new_name" ]; then
    echo '{"success":false,"message":"Usage: rename-connection.sh <old-name> <new-name>"}'
    exit 1
fi

if [ "$old_name" = "$new_name" ]; then
    echo '{"success":false,"message":"New name is the same as current name"}'
    exit 1
fi

if ! nmcli connection show "$old_name" &>/dev/null; then
    old_esc=$(echo "$old_name" | sed 's/"/\\"/g')
    echo "{\"success\":false,\"message\":\"Connection not found: $old_esc\"}"
    exit 1
fi

output=$(nmcli connection modify "$old_name" connection.id "$new_name" 2>&1)
if [ $? -ne 0 ]; then
    msg=$(echo "$output" | head -1 | sed 's/"/\\"/g')
    echo "{\"success\":false,\"message\":\"$msg\"}"
    exit 1
fi

new_esc=$(echo "$new_name" | sed 's/"/\\"/g')
echo "{\"success\":true,\"message\":\"Renamed to \\\"$new_esc\\\"\"}"
