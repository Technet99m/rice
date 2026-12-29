# quick-launch

A lightweight app launcher with a built-in calculator, made with [Quickshell](https://quickshell.outfoxxed.me/). It replaces vicinae for launching apps and quick calculations, and follows the colors set by [theme-switch](../theme-switch).

It stays running with a hidden window and uses about 60 MB of memory (PSS). Vicinae's processes used about 160 MB on the same machine.

## Requirements

- Hyprland
- `quickshell`, `gawk`, `wl-clipboard`
- `ttf-fira-sans` and `ttf-firacode-nerd`
- To set addresses: `networkmanager`, `jq`, `python` and `libnotify`

```bash
sudo pacman -S --needed quickshell gawk wl-clipboard networkmanager jq python libnotify ttf-fira-sans ttf-firacode-nerd
```

There is nothing to compile, and Quickshell is packaged for both Arch Linux and Arch Linux ARM (aarch64).

## Setup

The [bootstrap script](../README.md#setup) installs quick-launch with the rest of the rice. Add this to the Hyprland Lua config:

```lua
hl.on("hyprland.start", function()
    hl.exec_cmd("~/dev/rice/quick-launch/launch.sh start")
end)

hl.bind("SUPER + Space", hl.dsp.global("quick-launch:toggle"))

hl.layer_rule({
    name = "quick-launch-blur",
    match = { namespace = "quick-launch" },
    blur = true,
    ignore_alpha = 0.1,
})
```

`launch.sh start` runs quick-launch as a systemd user service, which restarts it after a crash. It does nothing if the service is already running.

| Command | Action |
|---------|--------|
| `launch.sh restart` | Apply changed or pulled code. Quick-launch does not reload itself. |
| `systemctl --user status quick-launch` | Show whether it is running |
| `systemctl --user stop quick-launch` | Stop it until the next `launch.sh start` or login |
| `journalctl --user -u quick-launch` | Show its log |

There is no unit file to install or enable. `launch.sh` creates the service with the environment it was started in, because launched apps need the variables set in the Hyprland config. A changed variable applies after the next login.

`launch.sh` without arguments toggles the window and starts quick-launch if it isn't running, so it also works as a key binding. The global shortcut opens faster because it starts no process.

## Usage

| Key | Action |
|-----|--------|
| `↑` / `↓`, `Tab` / `Shift+Tab`, `Ctrl+P` / `Ctrl+N`, `Ctrl+K` / `Ctrl+J` | Move the selection |
| `Enter` | Launch the app, or copy the result |
| `Esc` or a click outside | Close |

With an empty search field, the list shows the most used apps first.

App searches typed on the Ukrainian layout by mistake still work: `еуду` finds the same apps as `tele`.

### Calculator

Type a calculation and press `Enter` to copy the result.

| Example | Result |
|---------|--------|
| `1,200 * 1.2` | 1,440 |
| `2^10`, `5!`, `10 % 3` | 1,024, 120, 1 |
| `200 + 10%`, `20% of 150` | 220, 30 |
| `sqrt 16`, `log(8, 2)`, `max(1, 2, 3)` | 4, 3, 3 |
| `2pi`, `sin(pi / 2)` | 6.28318530718, 1 |
| `0xff + 0b101` | 260 |

Functions: `sqrt cbrt abs exp ln log log2 sin cos tan asin acos atan deg rad floor ceil round min max`. Angles are in radians; `rad(90)` converts from degrees. Constants: `pi`, `tau`, `e`.

Names such as `t3` or `7-zip` are treated as app searches. Start with `=` to force a calculation, for example `=pi`. Unit and currency conversion are not supported.

### IP address

Type an address with its prefix length, such as `192.168.1.50/24`, to set it on a network interface. There is one row for each connected Wi-Fi and for each Ethernet interface. `Enter` applies the change right away, and a notification shows the result.

- The address is saved in the NetworkManager profile named in the row. For Wi-Fi, that is the current network.
- An Ethernet interface without a cable gets the address when it connects.
- The current gateway is kept if it is in the new network. Otherwise the first address of the network is used. The row shows which one.
- DNS is set to 8.8.8.8 and 8.8.4.4, as in [quick-nm](../quick-nm).

Type `dhcp` to switch an interface back to an automatic address.

## How apps are found

The rules match vicinae 0.31:

- Desktop files are read from `applications/` in `XDG_DATA_HOME`, then in each `XDG_DATA_DIRS` entry, including subdirectories. The first file with a given ID wins, so a copy in `~/.local/share/applications` overrides the system one.
- `Hidden`, `NoDisplay`, `OnlyShowIn`, `NotShowIn` and `TryExec` decide whether an app is shown.
- Names and keywords use the system language. The untranslated name is searchable too.
- `Terminal=true` apps open in the terminal chosen by `xdg-terminals.list`, or else in the first one installed.
- On a uwsm session, apps are started through `uwsm-app`. Otherwise `systemd-run` gives each app its own scope.

Apps are scanned again each time the window opens, so new apps appear without a restart.

Usage counts are stored in `~/.local/state/quick-launch/history.json`. On the first run they are copied from vicinae's history, if there is one.

## Theme

`Theme.qml` reads `~/.config/tc99m/current-theme` and changes colors as soon as theme-switch writes it. Without theme-switch it uses the purple palette at the top of that file. Window size, number of rows and background opacity are at the top of `Launcher.qml`.

## Testing

```bash
tests/run.sh
```

The JavaScript modules are tested in Qt's own engine with `qmltestrunner`, which comes with Quickshell's `qt6-declarative` dependency.

## Structure

```
quick-launch/
├── shell.qml              Entry point: global shortcut and IPC
├── Launcher.qml           Search window
├── AppStore.qml           App list, usage history, launching
├── Theme.qml              Live theme colors, a link to ../shared/Theme.qml
├── launch.sh              Systemd service: start, toggle, restart
├── lib/
│   ├── apps.mjs           Desktop file parsing and visibility rules
│   ├── search.mjs         Ranking
│   ├── ipv4.mjs           Address parsing, a link to ../shared/ipv4.mjs
│   └── calc.mjs           Calculator
├── scripts/
│   ├── scan-apps.sh       Reads all desktop files in one pass
│   ├── list-interfaces.sh Interfaces whose address can be set
│   └── set-address.sh     Sets an address with quick-nm's script
└── tests/
```
