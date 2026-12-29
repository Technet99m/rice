#!/usr/bin/env bash
# List the Wi-Fi and Ethernet interfaces whose address can be set, one per line:
#   device <tab> wifi|ethernet <tab> state <tab> gateway <tab> profile UUID <tab> profile name
# Tunnels, bridges and containers are left out. Wi-Fi is listed while it is connected,
# because its address belongs to the network. Ethernet is listed without a cable too,
# with the profile it used last.
export LC_ALL=C.UTF-8

# Read once, and only if an interface needs it
profiles=""

last_profile() { # device
    local uuid type device name bound
    while IFS=: read -r uuid type _ device name; do
        [ "$type" = 802-3-ethernet ] && [ -z "$device" ] || continue
        bound=$(nmcli -g connection.interface-name connection show "$uuid")
        if [ -z "$bound" ] || [ "$bound" = "$1" ]; then
            printf '%s:%s\n' "$uuid" "$name"
            return
        fi
    done <<< "$profiles"
}

# The name comes last because it can contain the separator
while IFS=: read -r device type state uuid name; do
    case "$type:$state" in
        *:unmanaged|*externally*) continue ;;
        wifi:*|ethernet:*) ;;
        *) continue ;;
    esac
    if [ -z "$uuid" ] && [ "$type" = ethernet ]; then
        [ -n "$profiles" ] ||
            profiles=$(nmcli -t -e no -f UUID,TYPE,TIMESTAMP,DEVICE,NAME connection show | sort -t: -k3,3nr)
        IFS=: read -r uuid name < <(last_profile "$device")
    fi
    [ -n "$uuid" ] || continue
    gateway=""
    [ "$state" = unavailable ] || gateway=$(nmcli -g IP4.GATEWAY device show "$device")
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$device" "$type" "$state" "$gateway" "$uuid" "$name"
done < <(nmcli -t -e no -f DEVICE,TYPE,STATE,CON-UUID,CONNECTION device)
