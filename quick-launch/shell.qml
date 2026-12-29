//@ pragma ShellId quick-launch
//@ pragma StateDir $BASE/quick-launch
//@ pragma DropExpensiveFonts
// The window is small and mostly static, so the GPU renderer only costs memory
//@ pragma Env QT_QUICK_BACKEND = software

// quick-launch/shell.qml — stays running with a hidden window; toggled over IPC
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

ShellRoot {
    id: root

    // Quickshell crashes on exit if it hot-reloaded while a GlobalShortcut exists,
    // for example after a git pull. Use `launch.sh restart` to apply changes.
    settings.watchFiles: false

    Theme { id: theme }
    AppStore { id: store }

    Launcher {
        id: launcher
        theme: theme
        store: store
    }

    // hl.dsp.global("quick-launch:toggle") — no process to start on each key press
    GlobalShortcut {
        appid: "quick-launch"
        name: "toggle"
        description: "Toggle the app launcher"
        onPressed: launcher.toggle()
    }

    // quickshell ipc -p <this directory> call launcher toggle
    IpcHandler {
        target: "launcher"

        function toggle(): void { launcher.toggle() }
        function open(): void { launcher.open() }
        function close(): void { launcher.close() }
        // For scripts and debugging: what a query would show, as JSON
        function query(text: string): string { return JSON.stringify(launcher.results(text)) }
    }
}
