#!/usr/bin/env bash
# Output JSON: {"enabled":bool,"networks":[{"ssid":"...","signal":N,"security":"...","active":bool}]}
# Callable from terminal: bash list-wifi.sh

wifi_state=$(nmcli radio wifi 2>/dev/null)
if [ "$wifi_state" != "enabled" ]; then
    echo '{"enabled":false,"networks":[]}'
    exit 0
fi

python3 - <<'PYEOF'
import subprocess, json, re

result = subprocess.run(
    ['nmcli', '--color', 'no', '-m', 'multiline', '-f', 'ACTIVE,SSID,SIGNAL,SECURITY',
     'dev', 'wifi', 'list', '--rescan', 'no'],
    capture_output=True, text=True
)

networks = []
cur = {}
for line in result.stdout.splitlines():
    line = line.strip()
    if not line:
        continue
    m = re.match(r'^(ACTIVE|SSID|SIGNAL|SECURITY):\s*(.*)', line)
    if not m:
        continue
    key, val = m.group(1), m.group(2).strip()
    # New entry starts when we see ACTIVE again and already have a cur
    if key == 'ACTIVE' and cur:
        networks.append(cur)
        cur = {}
    if   key == 'ACTIVE':   cur['active']   = (val == 'yes')
    elif key == 'SSID':     cur['ssid']     = val if val != '--' else ''
    elif key == 'SIGNAL':   cur['signal']   = int(val) if val.isdigit() else 0
    elif key == 'SECURITY': cur['security'] = val if val != '--' else ''

if cur:
    networks.append(cur)

# Deduplicate by SSID — keep active or highest signal
seen = {}
for n in networks:
    ssid = n.get('ssid', '')
    if not ssid:
        continue
    if ssid not in seen or n.get('active') or n['signal'] > seen[ssid]['signal']:
        seen[ssid] = n

unique = sorted(seen.values(), key=lambda x: (not x.get('active', False), -x.get('signal', 0)))
print(json.dumps({'enabled': True, 'networks': unique}))
PYEOF
