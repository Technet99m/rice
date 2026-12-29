#!/usr/bin/env bash
# List interfaces and set addresses with a fake NetworkManager.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -r "$tmp"' EXIT
mkdir "$tmp/bin"
export LOG="$tmp/log" ADDRESS="" MODIFY=true

cat > "$tmp/bin/nmcli" <<'MOCK'
#!/usr/bin/env bash
case "$*" in
    *CON-UUID,CONNECTION\ device) cat <<'LIST'
wlan0:wifi:connected:u-wifi:Home: 5G
wg0:wireguard:connected (externally):u-wg:wg0
eth0:ethernet:unavailable::
eth1:ethernet:connected:u-eth1:Office
veth1:ethernet:unmanaged::
eth2:ethernet:connected (externally):u-ext:eth2
wlan1:wifi:disconnected::
LIST
        ;;
    *TIMESTAMP,DEVICE,NAME\ connection\ show) cat <<'LIST'
u-old:802-3-ethernet:100::Old
u-wifi:802-11-wireless:900:wlan0:Home
u-new:802-3-ethernet:200::Bench: test
u-other:802-3-ethernet:300::For another port
u-eth1:802-3-ethernet:400:eth1:Office
LIST
        ;;
    *interface-name*u-other) echo eth9 ;;
    *interface-name*) echo ;;
    *IP4.GATEWAY*wlan0) echo 192.168.1.254 ;;
    *IP4.GATEWAY*) echo ;;
    *IP4.ADDRESS*) echo "$ADDRESS" ;;
    connection\ modify*) echo "$*" >> "$LOG"; $MODIFY || { echo 'Error: "no" permission'; exit 1; } ;;
    connection\ up*) echo "$*" >> "$LOG" ;;
esac
MOCK
printf '#!/usr/bin/env bash\necho "notify $*" >> "$LOG"\n' > "$tmp/bin/notify-send"
chmod +x "$tmp/bin/"*
export PATH="$tmp/bin:$PATH"

diff <(scripts/list-interfaces.sh | tr '\t' '|') - <<'EXPECTED'
wlan0|wifi|connected|192.168.1.254|u-wifi|Home: 5G
eth0|ethernet|unavailable||u-new|Bench: test
eth1|ethernet|connected||u-eth1|Office
EXPECTED

check() { # expected log lines, then set-address.sh arguments
    local expected="$1"; shift
    : > "$LOG"
    scripts/set-address.sh "$@" || true
    diff <(printf '%s\n' "$expected") "$LOG"
}
modify='connection modify u-1 ipv4.method manual ipv4.addresses'
dns='ipv4.dns 8.8.8.8,8.8.4.4'

ADDRESS="10.0.0.9/8 | 192.168.1.70/26" check "$modify 192.168.1.70/26 ipv4.gateway 192.168.1.126 $dns
connection up u-1
notify -a quick-launch eth0 is now 192.168.1.70/26 Gateway: 192.168.1.126" \
    eth0 u-1 192.168.1.70/26 192.168.1.126
check "$modify 192.168.1.1/24 ipv4.gateway  $dns
connection up u-1
notify -a quick-launch 192.168.1.1/24 saved for eth0 It applies when eth0 connects. Gateway: none" \
    eth0 u-1 192.168.1.1/24 none
MODIFY=false check "$modify 10.0.0.2/24 ipv4.gateway 10.0.0.1 $dns
notify -a quick-launch -u critical Could not set 10.0.0.2/24 on eth0 Error: \"no\" permission" \
    eth0 u-1 10.0.0.2/24 10.0.0.1

auto='connection modify u-1 ipv4.method auto ipv4.addresses  ipv4.gateway  ipv4.dns '
ADDRESS="10.0.0.9/8 | 192.168.1.70/26" check "$auto
connection up u-1
notify -a quick-launch eth0 uses DHCP Address: 10.0.0.9/8, 192.168.1.70/26" eth0 u-1 dhcp
check "$auto
connection up u-1
notify -a quick-launch DHCP saved for eth0 It gets an address when it connects." eth0 u-1 dhcp
MODIFY=false check "$auto
notify -a quick-launch -u critical Could not set DHCP on eth0 Error: \"no\" permission" eth0 u-1 dhcp

# Without a gateway argument, as quick-nm calls it
: > "$LOG"
bash ../quick-nm/scripts/edit-connection.sh u-1 192.168.1.70/26 | jq -e '.gateway == "192.168.1.65"' >/dev/null
bash ../quick-nm/scripts/edit-connection.sh u-1 192.168.1.1/24 | jq -e '.success and .gateway == ""' >/dev/null
if bash ../quick-nm/scripts/edit-connection.sh u-1 192.168.1.0/24 >/dev/null; then
    echo "a network address was accepted"
    exit 1
fi

echo "Address checks passed"
