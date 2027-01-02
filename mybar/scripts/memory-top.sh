#!/usr/bin/env bash
# Split used RAM (MemTotal - MemAvailable) into the top 10 process groups and
# the memory no process owns, without counting anything twice.
# Process grouping is derived from the live ppid tree, cached for 30s.
# Output: {"processes":[{"name":"...","mb":N,"pct":N.N}, ...],"system":[...]}

tmp_kb=$(df -k --output=fstype,used /tmp | awk '$1 == "tmpfs" { print $2 }')
zram_kb=$(zramctl --noheadings --bytes --output TOTAL,MOUNTPOINT 2>/dev/null |
    awk '$2 == "[SWAP]" { sum += $1 } END { print int(sum / 1024) }')

python3 - "${tmp_kb:-0}" "${zram_kb:-0}" <<'EOF'
import os, sys, json, time

tmp_kb, zram_kb = map(int, sys.argv[1:])
PROC       = os.environ.get('PROC_DIR', '/proc')
CACHE_FILE = os.environ.get('TMPDIR', '/tmp') + '/mybar-procgroups.cache'
CACHE_TTL  = 30  # seconds between tree rebuilds

# Processes that act as session boundaries — stop walking up at their parent
BOUNDARIES = {
    'systemd', 'init',                                          # init systems
    'bash', 'zsh', 'sh', 'fish', 'nu', 'dash',                 # shells
    'login', 'sddm', 'sddm-helper', 'gdm', 'greetd', 'ly',    # session starters
    'start-hyprland',                                          # Hyprland launch wrapper
    'Hyprland', 'sway', 'niri', 'river', 'kwin_wayland',       # compositors
}

def build_group_map():
    """Walk /proc to build {pid: group_root_name} via ppid chains."""
    pid_info = {}  # pid -> (ppid, comm)
    for entry in os.listdir(PROC):
        if not entry.isdigit():
            continue
        pid = int(entry)
        try:
            with open(f'{PROC}/{pid}/comm') as f:
                comm = f.read().strip()
            with open(f'{PROC}/{pid}/status') as f:
                for line in f:
                    if line.startswith('PPid:'):
                        ppid = int(line.split()[1])
                        break
                else:
                    continue
            pid_info[pid] = (ppid, comm)
        except (FileNotFoundError, PermissionError, ProcessLookupError):
            continue

    group_map = {}

    def root_of(pid, visited=None):
        if pid in group_map:
            return group_map[pid]
        if visited is None:
            visited = set()
        if pid not in pid_info or pid in visited:
            return pid_info.get(pid, (0, str(pid)))[1]
        visited.add(pid)
        ppid, comm = pid_info[pid]
        # Stop if: no parent, parent is pid 1, cycle, or parent is a boundary
        parent_comm = pid_info.get(ppid, (0, 'systemd'))[1]
        if ppid <= 1 or ppid == pid or parent_comm in BOUNDARIES:
            return comm
        return root_of(ppid, visited)

    for pid in pid_info:
        group_map[pid] = root_of(pid)

    return group_map

# Load or rebuild the group map
try:
    if time.time() - os.path.getmtime(CACHE_FILE) < CACHE_TTL:
        with open(CACHE_FILE) as f:
            group_map = {int(k): v for k, v in json.load(f).items()}
    else:
        raise FileNotFoundError
except (FileNotFoundError, ValueError, KeyError):
    group_map = build_group_map()
    try:
        with open(CACHE_FILE, 'w') as f:
            json.dump({str(k): v for k, v in group_map.items()}, f)
    except PermissionError:
        pass

def read_kb(file):
    """Parse the 'Name:  123 kB' lines of a /proc file."""
    fields = {}
    with open(f'{PROC}/{file}') as f:
        for line in f:
            name, _, value = line.partition(':')
            if value.endswith(' kB\n'):
                fields[name] = int(value.split()[0])
    return fields

# Accumulate private memory per group. Shared memory is listed separately, and
# mapped files are page cache, which MemAvailable mostly counts as free.
acc = {}
swapped = 0
for entry in os.listdir(PROC):
    if not entry.isdigit():
        continue
    pid = int(entry)
    try:
        name = group_map.get(pid)
        if name is None:
            # Process appeared after cache was built — look up live
            with open(f'{PROC}/{pid}/comm') as f:
                name = f.read().strip()
        try:
            fields = read_kb(f'{pid}/smaps_rollup')
            private, swap = fields.get('Pss_Anon', 0), fields.get('SwapPss', 0)
        except PermissionError:
            # Other users' processes only expose these coarser totals
            fields = read_kb(f'{pid}/status')
            private, swap = fields.get('RssAnon', 0), fields.get('VmSwap', 0)
    except (FileNotFoundError, PermissionError, ProcessLookupError):
        continue
    acc[name] = acc.get(name, 0) + private
    swapped += swap

top = sorted(acc.items(), key=lambda x: -x[1])[:10]

mem    = read_kb('meminfo')
used   = mem['MemTotal'] - mem['MemAvailable']
shared = mem['Shmem']
# GPU buffers in use cannot be swapped, so swapped-out shared memory is assumed
# to be /tmp files. Their RAM cost is then part of the compressed swap.
swapped_shared = max(0, mem['SwapTotal'] - mem['SwapFree'] - mem['SwapCached'] - swapped)
tmp_ram = min(shared, max(0, tmp_kb - swapped_shared))

system = [
    ('Files in /tmp', tmp_ram),
    ('Other shared / GPU', shared - tmp_ram),
    ('Compressed swap', zram_kb + mem.get('Zswap', 0)),
    ('Kernel', sum(mem.get(field, 0) for field in
                   ('SUnreclaim', 'KernelStack', 'PageTables', 'SecPageTables', 'Percpu'))),
]
# Smaller processes, plus cache and reserves the kernel does not offer as available
system.append(('Other', max(0, used - sum(kb for _, kb in top + system))))

def rows(items):
    return [{"name": name[:20], "mb": round(kb/1024), "pct": round(kb/mem['MemTotal']*100, 1)}
            for name, kb in items if kb >= 1024]

print(json.dumps({"processes": rows(top), "system": rows(system)}, separators=(',', ':')))
EOF
