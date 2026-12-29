# rice

My Hyprland desktop, built with [Quickshell](https://quickshell.outfoxxed.me/). All apps follow the same theme.

| App | What it does |
|-----|--------------|
| [mybar](mybar) | Status bar |
| [quick-launch](quick-launch) | App launcher with a calculator, also sets IP addresses |
| [quick-nm](quick-nm) | Network manager |
| [theme-switch](theme-switch) | Theme picker, applies colors and wallpaper across the desktop |

## Setup

On an Arch machine:

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/Technet99m/rice/main/bootstrap.sh)
```

The script:

1. installs missing packages with pacman, and wlogout with yay or paru if you have one
2. clones this repository to `~/dev/rice`
3. links quick-nm into `~/.config/tc99m/`, applies a theme, and starts mybar and the quick-launch service
4. prints the lines to add to your Hyprland config, if they are missing

It is safe to run again: it only does what is still missing, and leaves an existing checkout, a running bar and its theme alone. From a checkout, run `./bootstrap.sh`.

| Variable | Meaning |
|----------|---------|
| `RICE_DIR` | Where to clone, instead of `~/dev/rice` |
| `RICE_GIT=git@github.com:Technet99m` | Clone over SSH |
| `NO_DEPS=1` | Don't install packages |

## Shared files

- `shared/Theme.qml` loads the theme colors for mybar, quick-launch and quick-nm.
- `shared/ipv4.mjs` parses addresses for quick-launch and quick-nm.

Each app has a link to the files it uses, because Quickshell can't import files from outside an app's own folder.

theme-switch writes the path of the active theme to `~/.config/tc99m/current-theme`, and `Theme.qml` watches that file.

## Testing

```bash
tests/run.sh
```

This runs the tests of all apps. They use mock devices, repositories and package managers, and install nothing.

## History

The apps were separate repositories until December 2026. Their commits are included here, and references such as `Technet99m/mybar#5` point to pull requests in the old, archived repositories.
