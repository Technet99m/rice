#!/usr/bin/env bash
# Run quick-launch as a systemd user service, or toggle its window.
#   launch.sh            toggle the window, starting quick-launch first if needed
#   launch.sh start      start it hidden, for autostart; does nothing if already running
#   launch.sh restart    apply changes made to its files
DIR="$(dirname "$(realpath "$0")")"
UNIT=quick-launch.service

toggle() { quickshell ipc -p "$DIR" call launcher toggle >/dev/null 2>&1; }

running() {
    case "$(systemctl --user show -P ActiveState "$UNIT")" in
        active|activating|reloading) return 0 ;;
        *) return 1 ;;
    esac
}

# Whether the service belongs to the caller's Hyprland session. Without uwsm, systemd
# does not notice a logout, so a new login can find the service of the old one. A caller
# whose own session is gone, such as an old tmux server, must not replace the service.
same_session() {
    [ ! -S "$XDG_RUNTIME_DIR/hypr/$HYPRLAND_INSTANCE_SIGNATURE/.socket.sock" ] ||
        [[ " $(systemctl --user show -P Environment "$UNIT") " == *" HYPRLAND_INSTANCE_SIGNATURE=$HYPRLAND_INSTANCE_SIGNATURE "* ]]
}

start() {
    # Fail before stopping anything if there is no user manager to start the service
    systemctl --user show -P Version >/dev/null || return

    # One start at a time, or a late one would stop the instance of the first
    exec 9>"${XDG_RUNTIME_DIR:-/run/user/$UID}/quick-launch.lock"
    flock 9

    if running; then
        same_session && return
        systemctl --user stop "$UNIT"
    fi

    # An instance that was started without the service would keep the shortcut
    quickshell kill -p "$DIR" >/dev/null 2>&1 && sleep 0.2

    # Launched apps inherit this environment. Hyprland's has variables that systemd's
    # lacks, such as GDK_SCALE and MOZ_ENABLE_WAYLAND. This is why the unit is created
    # here and not installed as a file. Restarts keep the environment.
    local name env=()
    for name in $(compgen -e); do
        case "$name" in
            # These describe the calling process
            _|PWD|OLDPWD|SHLVL|INVOCATION_ID|JOURNAL_STREAM|NOTIFY_SOCKET|SYSTEMD_EXEC_PID) ;;
            MANAGERPID*|MEMORY_PRESSURE_*|LISTEN_*|WATCHDOG_*|HL_INITIAL_WORKSPACE_TOKEN|XDG_ACTIVATION_TOKEN) ;;
            # And these the terminal it runs in
            TERM|COLORTERM|TERMINFO*|TERM_PROGRAM*|WINDOWID|VTE_VERSION|TMUX*|STY|SSH_TTY|GPG_TTY) ;;
            KITTY_*|ALACRITTY_*|WEZTERM_*|VIRTUAL_ENV*|CONDA_*|ELECTRON_RUN_AS_NODE) ;;
            *) env+=("--setenv=$name") ;;
        esac
    done

    # Quickshell's own crash handler would relaunch it too, next to systemd's restart
    env+=("--setenv=QS_DISABLE_CRASH_HANDLER=1")

    systemd-run --user --quiet --collect --unit="$UNIT" --service-type=exec \
        --description="quick-launch app launcher" \
        --property=PartOf=graphical-session.target \
        --property=Restart=on-failure --property=RestartSec=1 \
        "${env[@]}" -- quickshell -p "$DIR"
}

restart() {
    if running && same_session; then systemctl --user restart "$UNIT"; else start; fi
}

case "${1:-toggle}" in
    start)   start ;;
    restart) restart ;;
    toggle)
        toggle && exit
        start || exit
        for _ in {1..30}; do
            sleep 0.1
            toggle && exit
        done
        exit 1
        ;;
    *) echo "usage: $(basename "$0") [start|toggle|restart]" >&2; exit 2 ;;
esac
