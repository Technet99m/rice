#!/usr/bin/env bash
# Give an interface a static address and show the result as a notification.
# Usage: set-address.sh <device> <profile UUID> <address/prefix> <gateway, or none>
device="$1" uuid="$2" cidr="$3" gateway="$4"

edit="$(dirname "$(realpath "$0")")/../../quick-nm/scripts/edit-connection.sh"
result=$("$BASH" "$edit" "$uuid" "$cidr" "$gateway")

if ! jq -e .success <<< "$result" >/dev/null 2>&1; then
    notify-send -a quick-launch -u critical "Could not set $cidr on $device" \
        "$(jq -r .message <<< "$result" 2>/dev/null)"
    exit 1
fi

# The profile is saved even if it can't be activated, for example without a cable
if nmcli -g IP4.ADDRESS device show "$device" | tr -d ' ' | tr '|' '\n' | grep -qxF "$cidr"; then
    notify-send -a quick-launch "$device is now $cidr" "Gateway: $gateway"
else
    notify-send -a quick-launch "$cidr saved for $device" "It applies when $device connects. Gateway: $gateway"
fi
