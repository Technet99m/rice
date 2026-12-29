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

start() {
    running && return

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
            *) env+=("--setenv=$name") ;;
        esac
    done

    # Quickshell's own crash handler would relaunch it too, next to systemd's restart
    env+=("--setenv=QS_DISABLE_CRASH_HANDLER=1")

    # KillMode and OOMPolicy: outside uwsm, launched apps run inside this service, and
    # wl-copy always does. They must survive a restart.
    systemd-run --user --quiet --collect --unit="$UNIT" --service-type=exec \
        --description="quick-launch app launcher" \
        --property=PartOf=graphical-session.target \
        --property=Restart=on-failure --property=RestartSec=1 \
        --property=KillMode=process --property=OOMPolicy=continue \
        "${env[@]}" -- quickshell -p "$DIR"
}

restart() {
    if running; then systemctl --user restart "$UNIT"; else start; fi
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
