# quick-launch plan

## Goal and scope

Replace vicinae for the two things it is used for here: launching desktop apps
and quick calculations. It should use much less memory, follow the theme set by
[theme-switch](https://github.com/Technet99m/theme-switch), and run on Arch Linux
(x86_64) and Arch Linux ARM (aarch64).

Not in scope: extensions, clipboard history, file search, emoji, snippets,
currency rates and unit conversion.

## Stack

- **Quickshell (QML)**, like mybar, quick-nm and theme-switch. There is nothing to
  compile, and Quickshell is packaged in `extra` for both architectures.
- **Plain JavaScript modules** for app parsing, search and the calculator. QML loads
  them directly, and `qmltestrunner` tests them in the same engine. QML can't load
  TypeScript.
- **Bash + gawk** to read desktop files in one pass.

Settled by measurement or by reading vicinae 0.31.2:

- **Resident process, toggled on demand.** A cold Quickshell start took about 560 ms
  before the window appeared, which is too slow for a launcher.
- **Software rendering.** It used about 55 MB (PSS) in a test window, against about
  70 MB with the GPU renderer. Vicinae's processes used about 160 MB.
- **Own desktop file parser.** Quickshell's `DesktopEntries` ignores `OnlyShowIn`,
  `NotShowIn` and `Terminal`, and does not expose `TryExec`. Vicinae honours all four.

## Phases

1. **Usable launcher.** App discovery with vicinae's rules, ranked search with usage
   history, calculator, live theme, toggle script.
   Done when it can take over the vicinae key binding.
2. **Rice integration.** Add it to mybar's `bootstrap.sh` and to the Hyprland config,
   and stop starting the vicinae server.
   Done when a fresh machine gets quick-launch from the bootstrap script.
3. **ARM check.** Run it on a real Arch Linux ARM machine.
   Done when launch, search and calculator work there, with memory use noted.

## Open questions

- Should a query typed in the wrong keyboard layout (`еуду` for `tele`) still match?
- Are desktop actions, such as "New Private Window", worth adding?
- Is unit conversion missed after a few weeks of use?
