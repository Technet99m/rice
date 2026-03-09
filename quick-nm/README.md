# quick-nm

A Quickshell-based nmcli GUI popup for managing Wi-Fi and wired network connections.

## Features

- Lists nearby Wi-Fi networks with signal strength and security info
- Shows active connections
- Connect to Wi-Fi (uses saved credentials automatically)
- Edit IP configuration — static (CIDR) or DHCP
- Rename wired connections
- On-demand Wi-Fi scan
- Full keyboard navigation

## Requirements

- [Quickshell](https://quickshell.outfoxxed.me/)
- `nmcli` (NetworkManager)
- `python3`
- Fira Sans and FiraCode Nerd Font

## Usage

```bash
bash launch.sh
```

Or bind it to a keybinding in your compositor.

## Keyboard Shortcuts

| Key | Action |
|-----|--------|
| `↑` / `↓` | Navigate items |
| `Enter` | Connect to Wi-Fi / Edit connection |
| `E` | Edit focused connection |
| `R` | Rename focused wired connection |
| `S` | Scan for Wi-Fi networks |
| `Esc` | Go back / close |

## Scripts

All scripts are standalone and callable from the terminal:

```bash
bash scripts/list-wifi.sh                          # list nearby networks (cached)
bash scripts/scan-wifi.sh                          # rescan then list networks
bash scripts/get-connections.sh                    # list active connections
bash scripts/connect-wifi.sh "SSID" [password]    # connect to a network
bash scripts/edit-connection.sh "Name" 192.168.1.10/24  # set static IP
bash scripts/edit-connection.sh "Name" dhcp        # set DHCP
bash scripts/rename-connection.sh "Old" "New"      # rename a connection
```

## CIDR Notation

When setting a static IP, enter the address in CIDR notation.
Example: `192.168.44.15/24` → IP `192.168.44.15`, gateway `192.168.44.1`, mask `255.255.255.0`

The gateway and mask are previewed live as you type.
