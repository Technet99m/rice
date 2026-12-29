// AppStore.qml — installed apps, usage history, launching and network addresses

import QtQuick
import Quickshell
import Quickshell.Io
import "lib/apps.mjs" as Apps
import "lib/ipv4.mjs" as Ipv4
import "lib/search.mjs" as Search

QtObject {
    id: root

    property var apps:     []
    property var terminal: null
    property var history:  ({})

    // Launched processes get their own systemd scope. Inside quick-launch's service they
    // would be stopped with it, or keep it from starting again. By default, systemd-run
    // replaces $NAME in the arguments.
    readonly property var _scope: ["systemd-run", "--user", "--scope", "--quiet", "--collect", "--expand-environment=no"]

    // On a uwsm session, uwsm makes the scope, as with vicinae
    property var launchPrefix: _scope.concat("--")

    // Set for quick-launch only, see launch.sh
    readonly property var _environment: ({ QS_DISABLE_CRASH_HANDLER: null })

    readonly property string _home: Quickshell.env("HOME")

    function search(text) {
        return Search.search(apps, text, history, Date.now() / 1000)
    }

    // Reads all desktop files again. Takes about 30 ms, outside the UI process,
    // so it runs each time the launcher opens instead of watching directories.
    function refresh() {
        _scanner.running = true
    }

    function launch(app) {
        const command = Apps.launchCommand(app, terminal, launchPrefix)
        if (!command) {
            console.warn("No terminal emulator found to run " + app.id)
            return
        }
        Quickshell.execDetached({
            command: command,
            environment: _environment,
            workingDirectory: app.workingDirectory || _home
        })
        history = Search.recordLaunch(history, app.key, Math.floor(Date.now() / 1000))
        _historyFile.setText(JSON.stringify(history))
    }

    function copy(text) {
        // The default description is the command line, which would put the text in the journal
        Quickshell.execDetached({
            command: _scope.concat(["--description=quick-launch clipboard", "--", "wl-copy", "--", text]),
            environment: _environment
        })
    }

    // Interfaces whose address can be set: { device, type, state, gateway, profile, name }
    property var interfaces: []

    // Takes about 0.3 s, so it only runs when an address or "dhcp" is being typed
    function refreshInterfaces() {
        _interfaceList.running = true
    }

    function wantsInterfaces(text) {
        return Ipv4.startsLikeAddress(text) || Search.toUsLayout(text).trim().startsWith("dh")
    }

    // What setting the address, or DHCP, on each interface would do
    function addressChanges(text) {
        if (Search.toUsLayout(text).trim() === "dhcp")
            return interfaces.map(i => ({ interface: i, cidr: "dhcp", gateway: "" }))
        const parsed = Ipv4.parseCidr(text)
        return !parsed ? [] : interfaces.map(i => ({
            interface: i, cidr: parsed.cidr, gateway: Ipv4.gatewayFor(parsed, i.gateway)
        }))
    }

    // Outlives this process, and reports the result as a notification
    function setAddress(change) {
        Quickshell.execDetached({
            command: _scope.concat(["--description=quick-launch address change", "--",
                Quickshell.shellPath("scripts/set-address.sh"),
                change.interface.device, change.interface.profile, change.cidr, change.gateway || "none"]),
            environment: _environment
        })
    }

    property string _lastInterfaces: ""

    readonly property Process _interfaceList: Process {
        command: [Quickshell.shellPath("scripts/list-interfaces.sh")]
        stdout: StdioCollector {
            onStreamFinished: {
                // An unchanged list must not reset the selection
                if (text === root._lastInterfaces) return
                root._lastInterfaces = text
                root.interfaces = text.split("\n").filter(line => line !== "").map(line => {
                    const [device, type, state, gateway, profile, name] = line.split("\t")
                    return { device, type, state, gateway, profile, name }
                })
            }
        }
    }

    property string _lastScan: ""

    readonly property Process _scanner: Process {
        command: [Quickshell.shellPath("scripts/scan-apps.sh")]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text === root._lastScan) return
                root._lastScan = text
                const result = Apps.parseScan(text, {
                    locale: Quickshell.env("LC_ALL") || Quickshell.env("LC_MESSAGES") || Quickshell.env("LANG"),
                    desktops: (Quickshell.env("XDG_CURRENT_DESKTOP") || "").split(":")
                })
                root.terminal = result.terminal
                root.apps = result.apps
            }
        }
    }

    readonly property Process _uwsmCheck: Process {
        command: ["sh", "-c", "uwsm check is-active && command -v uwsm-app"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: if (text.trim() !== "") root.launchPrefix = ["uwsm-app", "--"]
        }
    }

    readonly property FileView _historyFile: FileView {
        path: Quickshell.statePath("history.json")
        printErrors: false
        onLoaded: {
            try {
                root.history = JSON.parse(text())
            } catch (error) {
                console.warn("Ignoring unreadable usage history: " + error)
            }
        }
        // First run: start from vicinae's usage history, if there is one
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound)
                root._vicinaeFile.path = (Quickshell.env("XDG_DATA_HOME") || root._home + "/.local/share")
                    + "/vicinae/metadata.json"
        }
    }

    readonly property FileView _vicinaeFile: FileView {
        printErrors: false
        onLoaded: {
            try {
                root.history = Search.importVicinae(text())
            } catch (error) {
                console.warn("Could not import vicinae usage history: " + error)
            }
        }
    }

    Component.onCompleted: refresh()
}
