#!/usr/bin/env bash
# Connect to a wifi network. Uses saved credentials if available.
# Usage: connect-wifi.sh <ssid> [password]
# Output JSON: {"success":bool,"message":"..."}
# Callable from terminal: bash connect-wifi.sh "MySSID" "mypassword"

ssid="$1"
password="$2"

if [ -z "$ssid" ]; then
    echo '{"success":false,"message":"No SSID provided"}'
    exit 1
fi

# Check if we have a saved connection for this SSID
saved=$(nmcli --color no -t -f NAME,TYPE connection show 2>/dev/null \
    | grep ':802-11-wireless$\|:wifi$' \
    | cut -d: -f1 \
    | while IFS= read -r name; do
        conn_ssid=$(nmcli --color no -g 802-11-wireless.ssid connection show "$name" 2>/dev/null)
        [ "$conn_ssid" = "$ssid" ] && echo "$name" && break
    done)

if [ -n "$saved" ]; then
    output=$(nmcli connection up "$saved" 2>&1)
    if [ $? -eq 0 ]; then
        ssid_esc=$(echo "$ssid" | sed 's/"/\\"/g')
        echo "{\"success\":true,\"message\":\"Connected to $ssid_esc\"}"
    else
        msg=$(echo "$output" | head -1 | sed 's/"/\\"/g')
        echo "{\"success\":false,\"message\":\"$msg\"}"
    fi
elif [ -n "$password" ]; then
    output=$(nmcli device wifi connect "$ssid" password "$password" 2>&1)
    if [ $? -eq 0 ]; then
        ssid_esc=$(echo "$ssid" | sed 's/"/\\"/g')
        echo "{\"success\":true,\"message\":\"Connected to $ssid_esc\"}"
    else
        msg=$(echo "$output" | head -1 | sed 's/"/\\"/g')
        echo "{\"success\":false,\"message\":\"$msg\"}"
    fi
else
    # No saved connection, no password — try open connect
    output=$(nmcli device wifi connect "$ssid" 2>&1)
    if [ $? -eq 0 ]; then
        ssid_esc=$(echo "$ssid" | sed 's/"/\\"/g')
        echo "{\"success\":true,\"message\":\"Connected to $ssid_esc\"}"
    else
        msg=$(echo "$output" | head -1 | sed 's/"/\\"/g')
        echo "{\"success\":false,\"message\":\"$msg\"}"
    fi
fi
