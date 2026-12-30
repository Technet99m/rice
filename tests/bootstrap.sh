#!/usr/bin/env bash
# Run bootstrap.sh twice in an empty home directory. The second run must change nothing.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT   # -f: git objects are read-only

export LOG="$tmp/log" INSTALLED="$tmp/installed" BAR="$tmp/bar-running"
mkdir -p "$tmp/bin" "$tmp/home/.config/hypr" "$tmp/remote"
touch "$LOG" "$INSTALLED"

mock() { printf '#!/usr/bin/env bash\n%s\n' "$2" > "$tmp/bin/$1"; chmod +x "$tmp/bin/$1"; }
# "-T name" checks for a package, "-S --needed names" installs
install='shift 2; echo "install $*" >> "$LOG"; printf "%s\n" "$@" | sed "s/^pipewire-pulse$/pulse-native-provider/" >> "$INSTALLED"'
mock pacman "if [ \"\$1\" = -T ]; then grep -qxF -- \"\$2\" \"\$INSTALLED\"; else $install; fi"
mock yay "$install"
mock sudo 'exec "$@"'
mock quickshell 'if [ -f "$BAR" ]; then echo "[{}]"; else echo "No running instances"; fi'

repo="$tmp/remote/rice.git"
script() { mkdir -p "$(dirname "$repo/$1")"; printf '#!/usr/bin/env bash\n%s\n' "$2" > "$repo/$1"; chmod +x "$repo/$1"; }
git init -q "$repo"
script mybar/shell.qml ''
script quick-nm/launch.sh ''
script quick-launch/launch.sh 'echo "quick-launch $*" >> "$LOG"'
script theme-switch/apply.sh 'echo apply >> "$LOG"; touch "$BAR"
echo "$(dirname "$0")/apply.sh" > "$HOME/.config/tc99m/current-theme"'
script theme-switch/themes/test.sh 'theme_name=Test'
git -C "$repo" add .
git -C "$repo" -c user.name=test -c user.email=test@localhost commit -qm test

cp bootstrap.sh "$tmp/bootstrap.sh"
bootstrap() {
    env HOME="$tmp/home" PATH="$tmp/bin:$PATH" RICE_GIT="$tmp/remote" RICE_DIR= NO_DEPS= \
        HYPRLAND_INSTANCE_SIGNATURE=test bash "$tmp/bootstrap.sh" > "$tmp/out" 2>&1
}
run() { bootstrap || { cat "$tmp/out"; exit 1; }; }
# Names, link targets, modification times and contents of everything in the home directory
state() { (cd "$tmp/home"; find . -printf '%p %l %T@\n' | sort; find . -type f -exec sha256sum {} + | sort); }

# Separate checkouts from before the apps were merged into one repo are not touched
mkdir -p "$tmp/home/dev/rice/mybar/.git"
state > "$tmp/before"
if bootstrap; then echo "bootstrap accepted a folder with other files"; exit 1; fi
grep -q 'has other files in it' "$tmp/out"
state > "$tmp/after"
diff "$tmp/before" "$tmp/after"
[ ! -s "$LOG" ]
rmdir "$tmp/home/dev/rice/mybar/.git" "$tmp/home/dev/rice/mybar"

# Left by an interrupted clone
mkdir -p "$tmp/home/dev/.rice.partial/.git"

run
[ ! -e "$tmp/home/dev/.rice.partial" ]
[ -d "$tmp/home/dev/rice/.git" ]
[ "$(readlink "$tmp/home/.config/tc99m/quick-nm.sh")" = "$tmp/home/dev/rice/quick-nm/launch.sh" ]
grep -q '^install .*quickshell' "$LOG"
grep -qx 'install wlogout' "$LOG"
[ "$(grep -cx apply "$LOG")" = 1 ]
[ "$(tail -1 "$LOG")" = "quick-launch start" ]
grep -qx 'bindni = , code:64, global, mybar:vitals-left' "$tmp/out"
grep -qx 'bindni = , code:108, global, mybar:vitals-right' "$tmp/out"

state > "$tmp/before"
: > "$LOG"
run
state > "$tmp/after"
diff "$tmp/before" "$tmp/after"
# Starting the service again is the only action, and does nothing when it is running
[ "$(cat "$LOG")" = "quick-launch start" ]

# A bar that is not running is started again
config="$tmp/home/.config/hypr/hyprland.lua"
echo '-- theme-switch/apply.sh' > "$config"
rm "$BAR"
run
grep -qx apply "$LOG"
grep '^hl.bind.*code:64.*mybar:vitals-left' "$tmp/out" >> "$config"
run
! grep -q 'mybar:vitals-left' "$tmp/out" || exit 1
grep '^hl.bind.*code:108.*mybar:vitals-right' "$tmp/out" >> "$config"
for flag in non_consuming ignore_mods; do
    [ "$(grep -c "$flag = true" "$config")" = 2 ]
done
run
! grep -q 'mybar:vitals-' "$tmp/out" || exit 1

echo "Bootstrap checks passed"
