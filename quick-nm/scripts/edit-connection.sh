#!/usr/bin/env bash
# Edit an nmcli connection's IP configuration.
# Usage: edit-connection.sh <connection-name or UUID> <cidr|dhcp> [gateway|none]
#   Without a gateway, the first address of the network is used.
#   cidr example: edit-connection.sh "Wired connection 1" 192.168.44.15/24
#   dhcp example: edit-connection.sh "Wired connection 1" dhcp
# Output JSON: {"success":bool,"message":"...","ip":"...","gateway":"...","mask":"..."}
# Callable from terminal: bash edit-connection.sh "MyConn" 192.168.1.10/24

conn="$1"
mode="$2"

if [ -z "$conn" ] || [ -z "$mode" ]; then
    echo '{"success":false,"message":"Usage: edit-connection.sh <name> <cidr|dhcp> [gateway|none]"}'
    exit 1
fi

# Verify connection exists
if ! nmcli connection show "$conn" &>/dev/null; then
    conn_esc=$(echo "$conn" | sed 's/"/\\"/g')
    echo "{\"success\":false,\"message\":\"Connection not found: $conn_esc\"}"
    exit 1
fi

if [ "$mode" = "dhcp" ]; then
    output=$(nmcli connection modify "$conn" \
        ipv4.method auto \
        ipv4.addresses "" \
        ipv4.gateway "" \
        ipv4.dns "" 2>&1)
    if [ $? -ne 0 ]; then
        msg=$(echo "$output" | head -1 | sed 's/"/\\"/g')
        echo "{\"success\":false,\"message\":\"$msg\"}"
        exit 1
    fi
    nmcli connection up "$conn" &>/dev/null
    echo '{"success":true,"message":"Set to DHCP (automatic)","ip":"","gateway":"","mask":""}'
    exit 0
fi

# Validate CIDR format
if ! echo "$mode" | grep -qE '^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}/[0-9]{1,2}$'; then
    echo "{\"success\":false,\"message\":\"Invalid CIDR format. Expected x.x.x.x/prefix (e.g. 192.168.1.10/24)\"}"
    exit 1
fi

# Compute gateway and mask via Python
parsed=$(python3 - "$mode" "$3" <<'PYEOF'
import sys, json, ipaddress

try:
    host = ipaddress.IPv4Interface(sys.argv[1])
    net  = host.network
    assert 0 < net.prefixlen <= 30 and host.ip not in (net[0], net[-1])
except Exception as e:
    print(json.dumps({"error": str(e)}))
    sys.exit(1)

# The first address of the network, unless that is the host itself
gateway = sys.argv[2] or ("none" if host.ip == net[1] else str(net[1]))

print(json.dumps({
    "ip":      str(host.ip),
    "prefix":  net.prefixlen,
    "mask":    str(net.netmask),
    "gateway": "" if gateway == "none" else gateway,
}))
PYEOF
)

if echo "$parsed" | python3 -c "import sys,json; d=json.load(sys.stdin); sys.exit(0 if 'error' not in d else 1)" 2>/dev/null; then
    ip=$(echo "$parsed"      | python3 -c "import sys,json; print(json.load(sys.stdin)['ip'])")
    mask=$(echo "$parsed"    | python3 -c "import sys,json; print(json.load(sys.stdin)['mask'])")
    gateway=$(echo "$parsed" | python3 -c "import sys,json; print(json.load(sys.stdin)['gateway'])")
else
    echo "{\"success\":false,\"message\":\"Failed to parse CIDR: $mode\"}"
    exit 1
fi

output=$(nmcli connection modify "$conn" \
    ipv4.method   manual \
    ipv4.addresses "$mode" \
    ipv4.gateway  "$gateway" \
    ipv4.dns      "8.8.8.8,8.8.4.4" 2>&1)

if [ $? -ne 0 ]; then
    msg=$(echo "$output" | head -1 | sed 's/"/\\"/g')
    echo "{\"success\":false,\"message\":\"$msg\"}"
    exit 1
fi

nmcli connection up "$conn" &>/dev/null

ip_esc=$(echo "$ip"      | sed 's/"/\\"/g')
gw_esc=$(echo "$gateway" | sed 's/"/\\"/g')
mask_esc=$(echo "$mask"  | sed 's/"/\\"/g')
echo "{\"success\":true,\"message\":\"Applied $mode — gateway: ${gw_esc:-none}\",\"ip\":\"$ip_esc\",\"gateway\":\"$gw_esc\",\"mask\":\"$mask_esc\"}"
