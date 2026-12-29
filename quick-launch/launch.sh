#!/usr/bin/env bash
# Start quick-launch, or toggle its window.
#   launch.sh            toggle the window, starting quick-launch first if needed
#   launch.sh start      start it hidden, for autostart
#   launch.sh restart    apply changes made to its files
DIR="$(dirname "$(realpath "$0")")"

start()  { quickshell -n -d -p "$DIR"; }
toggle() { quickshell ipc -p "$DIR" call launcher toggle >/dev/null 2>&1; }

case "${1:-toggle}" in
    start)   start ;;
    toggle)  toggle || { start && toggle; } ;;
    restart) quickshell kill -p "$DIR" >/dev/null 2>&1; sleep 0.2; start ;;
    *)       echo "usage: $(basename "$0") [start|toggle|restart]" >&2; exit 2 ;;
esac
