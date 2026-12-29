#!/usr/bin/env bash
# Output JSON array of wifi/ethernet connections with active status and ssid (for wifi)
# [{"name":"...","type":"wifi|ethernet","device":"...","active":bool,"ssid":"..."}]
# Callable from terminal: bash get-connections.sh

python3 - <<'PYEOF'
import subprocess, json, re

all_result = subprocess.run(
    ['nmcli', '--color', 'no', '-m', 'multiline', '-f', 'NAME,TYPE,DEVICE', 'connection', 'show'],
    capture_output=True, text=True
)

active_result = subprocess.run(
    ['nmcli', '--color', 'no', '-t', '-f', 'NAME', 'connection', 'show', '--active'],
    capture_output=True, text=True
)
active_names = set(l.strip() for l in active_result.stdout.splitlines() if l.strip())

TYPE_MAP = {
    '802-11-wireless': 'wifi',
    '802-3-ethernet':  'ethernet',
    'wifi':            'wifi',
    'ethernet':        'ethernet',
}

connections = []
cur = {}
for line in all_result.stdout.splitlines():
    line = line.strip()
    if not line:
        continue
    m = re.match(r'^(NAME|TYPE|DEVICE):\s*(.*)', line)
    if not m:
        continue
    key, val = m.group(1), m.group(2).strip()
    # New entry when NAME appears again
    if key == 'NAME' and cur:
        connections.append(cur)
        cur = {}
    if   key == 'NAME':   cur['name']   = val
    elif key == 'TYPE':   cur['type']   = val
    elif key == 'DEVICE': cur['device'] = val if val != '--' else ''

if cur:
    connections.append(cur)

filtered = []
for c in connections:
    if c.get('type') not in TYPE_MAP:
        continue
    c['type']   = TYPE_MAP[c['type']]
    c['active'] = c['name'] in active_names
    # Fetch stored SSID for wifi connections
    if c['type'] == 'wifi':
        r = subprocess.run(
            ['nmcli', '--color', 'no', '-g', '802-11-wireless.ssid',
             'connection', 'show', c['name']],
            capture_output=True, text=True
        )
        c['ssid'] = r.stdout.strip()
    else:
        c['ssid'] = ''
    filtered.append(c)

filtered.sort(key=lambda x: (not x.get('active', False), x['name'].lower()))
print(json.dumps(filtered))
PYEOF
