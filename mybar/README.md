# mybar

A minimal but opinionated Wayland status bar built with [Quickshell](https://quickshell.outfoxxed.me/) (QML). Designed as a Waybar replacement for Hyprland, with live theme switching driven by [theme-switch](../theme-switch).

## Features

- **Workspaces** — 10 persistent Hyprland workspace buttons per screen
- **Clock** — current time and date
- **Memory** — used / total RAM. Hover lists the top process groups, then the memory no process owns (files in `/tmp` when it is a tmpfs, GPU and other shared buffers, compressed swap, kernel) and the remainder, adding up to the used total. Hold either Alt key to expand it in place with a RAM meter, CPU load, temperature when available, and download and upload graphs.
- **Updates** — pending package count (Arch via `checkupdates` + yay/paru AUR; Fedora via `dnf`)
- **Sound** — volume, mic mute, bluetooth status; scroll to change volume
- **Network** — WiFi or Ethernet, in the accent color while WireGuard is active; hover lists the WiFi network and signal, the addresses of physical interfaces, then of WireGuard ones with the networks routed through them
- **Battery** — capacity and time estimate, hidden when no battery is present
- **Power** — left-click for wlogout, right-click to lock with hyprlock
- **Live theming** — colors reload instantly when you switch themes with theme-switch

## Dependencies

| Tool | Purpose |
|------|---------|
| [Quickshell](https://quickshell.outfoxxed.me/) | Shell framework (QML runtime) |
| Hyprland | Window manager (workspace IPC) |
| NetworkManager (`nmcli`) | Network status |
| PipeWire + WirePlumber (`wpctl`, `pactl`) | Audio/bluetooth status |
| `rfkill` | Bluetooth adapter detection |
| `checkupdates` (`pacman-contrib`) | Arch update checking |
| yay or paru | AUR update checking (optional) |
| hyprlock | Lock screen (right-click power button) |
| wlogout (AUR) | Power menu (left-click power button) |
| `jq`, `python3` | Network, update and power menu JSON, system vitals and memory breakdown tooltip |
| pavucontrol, blueman, kitty | Click actions (volume, bluetooth, updates) |
| FiraCode Nerd Font Mono | Icon glyphs |
| Fira Sans | Label text |

## Installation

mybar is part of the [rice repository](../README.md#setup), whose bootstrap script installs everything. All script paths are resolved relative to the QML files at runtime, so the repository works from any directory.

### Theme integration

mybar reads colors from `~/.config/tc99m/current-theme`, the same file written by [theme-switch](../theme-switch), and picks up color changes instantly via file watching. Without it the bar falls back to the purple palette in `Theme.qml`.

### Fonts

Install FiraCode Nerd Font Mono and Fira Sans (e.g. from your distro's repos or [nerdfonts.com](https://www.nerdfonts.com)):

```bash
# Arch
sudo pacman -S ttf-fira-sans
yay -S ttf-firacode-nerd
```

## Usage

```bash
# Launch (from the cloned directory)
quickshell -p .

# Or use the helper script (kills any running instance first)
bash launch.sh
```

To autostart with Hyprland, add to `hyprland.conf` (adjust path to where you cloned):

```
exec-once = bash ~/dev/rice/mybar/launch.sh
```

To use themes, start `theme-switch/apply.sh` instead — it applies the saved theme and then starts mybar.

### Hold Alt for vitals

Add these bindings to `hyprland.lua`. They pass Alt through to applications and work with other modifiers. Each physical Alt key has its own binding so the widget stays expanded until both are released.

```lua
hl.bind("code:64", hl.dsp.global("mybar:vitals-left"), { non_consuming = true, ignore_mods = true })
hl.bind("code:108", hl.dsp.global("mybar:vitals-right"), { non_consuming = true, ignore_mods = true })
```

For `hyprland.conf`, use these instead.

```ini
bindni = , code:64, global, mybar:vitals-left
bindni = , code:108, global, mybar:vitals-right
```

The bar samples once a second and keeps 30 seconds of history. The CPU graph scales to recent activity and highlights readings above 80%. Network rates count physical interfaces to avoid counting VPN traffic twice. Narrow screens use a two-line readout that shows only RAM and CPU when space is especially tight.

## Defaults and customization

All monitors share the same system checks. Each bar handles its own scrolling and hover state.

| Widget | Action | Default |
|--------|--------|---------|
| NetworkWidget | click | `~/.config/tc99m/quick-nm.sh` if present, otherwise `nm-connection-editor` |
| SoundWidget (BT section) | click | `blueman-manager` |
| UpdatesWidget | hover | Show up to 20 packages at a time. Scroll over the count or list, or drag the scrollbar to see the rest. |
| UpdatesWidget | left-click | Open Kitty with yay, paru or `sudo pacman -Syu` on Arch, or `sudo dnf upgrade` on Fedora |
| UpdatesWidget | right-click | Refresh the package list |
| PowerWidget | left-click | `wlogout` (with margin calculated from monitor resolution) |
| PowerWidget | right-click | `hyprlock` |

The updates command lives in `scripts/check-updates.sh`. Other click actions live in their widget files.

## Testing

Run `bash tests/status.sh` to check vitals, the memory breakdown, network, audio, battery and update handling with mock devices and package managers. The tests use a fake terminal and do not install packages.

## File structure

```
mybar/
├── shell.qml              — ShellRoot entry; spawns one Bar per screen
├── Bar.qml                — PanelWindow (top-anchored, 36 px); wires up all widgets
├── Theme.qml              — Link to ../shared/Theme.qml, the live color loader
├── launch.sh              — Helper: kills old instance and relaunches
├── widgets/
│   ├── qmldir             — QML module registry (add new widgets here)
│   ├── Icons.qml          — Nerd Font codepoint constants
│   ├── SystemStatus.qml   — Shared clock and system polling for all screens
│   ├── TooltipContainer.qml
│   ├── Workspaces.qml
│   ├── Clock.qml
│   ├── MemoryWidget.qml
│   ├── Vitals.qml
│   ├── UpdatesWidget.qml
│   ├── SoundWidget.qml
│   ├── NetworkWidget.qml / IpSection.qml
│   ├── BatteryWidget.qml
│   └── PowerWidget.qml
└── scripts/               — System data and widget actions
    ├── network-status.sh
    ├── battery-status.sh
    ├── sound-status.sh
    ├── vitals.py
    ├── check-updates.sh
    ├── localip.sh
    ├── bluetooth-status.sh
    ├── memory-top.sh
    ├── wlogout.sh
    └── vpn-status.sh
```

## Related apps

- [theme-switch](../theme-switch) — Quickshell-based fullscreen theme picker that drives mybar's live color reloading
- [quick-nm](../quick-nm) — Quickshell NetworkManager frontend
- [quick-launch](../quick-launch) — Quickshell app launcher with a built-in calculator
