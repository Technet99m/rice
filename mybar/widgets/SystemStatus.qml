pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// One set of processes for the whole shell, independent of the screen count.
Singleton {
    id: root

    component Poll: Process {
        id: poll
        required property string script
        property int interval: 0
        property var value: ({})

        command: ["bash", Qt.resolvedUrl("../scripts/" + script).toString().replace("file://", "")]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    poll.value = JSON.parse(text)
                } catch (error) {
                    console.warn(poll.script, error)
                }
            }
        }

        readonly property Timer timer: Timer {
            interval: poll.interval
            running: poll.interval > 0
            repeat: true
            triggeredOnStart: true
            onTriggered: poll.refresh()
        }

        function refresh() {
            if (!running) running = true
        }
    }

    readonly property SystemClock clock: SystemClock { precision: SystemClock.Minutes }
    readonly property Poll sound:     Poll { script: "sound-status.sh";     interval: 500 }
    readonly property Poll bluetooth: Poll { script: "bluetooth-status.sh"; interval: 2000 }
    readonly property Poll network:   Poll { script: "network-status.sh";   interval: 3000 }
    readonly property Poll ip:        Poll { script: "localip.sh";          interval: 5000 }
    readonly property Poll battery:   Poll { script: "battery-status.sh";   interval: 5000 }
    readonly property Poll updates:   Poll { script: "check-updates.sh";    interval: 1800000 }

    // Keep the last 30 seconds ready so even a short Alt press shows history.
    property var history: []
    readonly property var vitals: history[history.length - 1] ?? ({})
    readonly property Process sampler: Process {
        command: ["python3", Qt.resolvedUrl("../scripts/vitals.py").toString().replace("file://", "")]
        running: true
        stdout: SplitParser {
            onRead: data => {
                try {
                    root.history = [...root.history.slice(-29), JSON.parse(data)]
                } catch (error) {
                    console.warn("vitals.py", error)
                }
            }
        }
        readonly property Timer retry: Timer {
            interval: 2000
            running: !root.sampler.running
            repeat: true
            onTriggered: root.sampler.running = true
        }
    }

    // Only requested while the memory popup is open.
    readonly property Poll processes: Poll { script: "memory-top.sh"; value: [] }

    readonly property Process installer: Process {
        command: [...root.updates.command, "--install"]
        onRunningChanged: if (!running) root.updates.refresh()
    }
}
