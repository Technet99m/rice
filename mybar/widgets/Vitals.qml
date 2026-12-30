pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts

Item {
    id: root

    required property var theme
    required property var history
    readonly property var latest: history[history.length - 1] ?? ({})
    readonly property string cpu: (latest.cpu ?? "–") + "%"
    readonly property string ram: (latest.ram ?? "–") + "%"
    readonly property string temp: latest.temp == null ? "" : latest.temp + "°C"
    readonly property bool compact: width < 240

    function rate(bytes) {
        const units = ["B/s", "KiB/s", "MiB/s", "GiB/s"]
        let value = bytes ?? 0
        let unit = 0
        while (value >= 1024 && unit < units.length - 1) {
            value /= 1024
            unit += 1
        }
        return value.toFixed(unit && value < 10 ? 1 : 0) + units[unit]
    }

    component Label: Text {
        font.family: "FiraCode Nerd Font Mono"
        font.pixelSize: 12
        font.weight: Font.DemiBold
        color: root.theme.primary
    }

    component Graph: Row {
        id: graph
        required property string metric
        property color ink: root.theme.primary
        readonly property real ceiling: Math.max(metric === "cpu" ? 25 : 1024, ...root.history.map(s => s[metric] ?? 0))
        readonly property int columns: Math.max(1, Math.min(30, Math.floor(width / 3)))
        spacing: 1

        Repeater {
            model: graph.columns

            Rectangle {
                required property int index
                readonly property int sample: root.history.length - graph.columns + index
                readonly property real level: (root.history[sample]?.[graph.metric] ?? 0) / graph.ceiling
                anchors.bottom: parent.bottom
                width: Math.max(0, (graph.width + 1) / graph.columns - 1)
                height: Math.max(1, Math.round(graph.height * level))
                color: graph.metric === "cpu" && level > 0.8 ? root.theme.accent : graph.ink
                opacity: level > 0 ? 1 : 0.25
            }
        }
    }

    component Divider: Rectangle {
        width: 1
        height: 16
        color: root.theme.a(root.theme.primary, 0.2)
    }

    RowLayout {
        anchors.fill: parent
        visible: !root.compact
        spacing: 6

        Label {
            text: "RAM"
            color: root.theme.accent
        }
        Row {
            id: meter
            Layout.fillWidth: true
            Layout.preferredWidth: 60
            visible: root.width >= 300
            spacing: 1

            Repeater {
                model: 16
                Rectangle {
                    required property int index
                    width: (meter.width + 1) / 16 - 1
                    height: 12
                    color: index < 12 ? root.theme.primary : root.theme.accent
                    opacity: index < Math.round(root.latest.ram * 16 / 100) ? 1 : 0.18
                }
            }
        }
        Label {
            text: root.ram
            Layout.preferredWidth: 30
            horizontalAlignment: Text.AlignRight
        }
        Divider {}
        Label {
            text: "CPU"
            color: root.theme.accent
        }
        Graph {
            metric: "cpu"
            Layout.fillWidth: true
            Layout.preferredWidth: 80
            Layout.preferredHeight: 18
        }
        Label {
            text: root.cpu
            Layout.preferredWidth: 30
            horizontalAlignment: Text.AlignRight
        }
        Label {
            text: root.temp
            visible: text !== "" && root.width >= 270
        }
        Divider {}
        Column {
            Layout.fillWidth: true
            Layout.preferredWidth: 64
            visible: root.width >= 340
            spacing: 2

            Graph {
                metric: "down"
                width: parent.width
                height: 9
            }
            Graph {
                metric: "up"
                width: parent.width
                height: 9
                ink: root.theme.accent
            }
        }
        Column {
            Layout.preferredWidth: 72
            Label {
                text: "↓ " + root.rate(root.latest.down)
                font.pixelSize: 11
            }
            Label {
                text: "↑ " + root.rate(root.latest.up)
                font.pixelSize: 11
                color: root.theme.accent
            }
        }
    }

    Label {
        visible: root.compact
        anchors.fill: parent
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        font.pixelSize: 10
        fontSizeMode: Text.Fit
        text: "RAM " + root.ram + "  CPU " + root.cpu + " " + root.temp + "\n↓ " + root.rate(root.latest.down) + "  ↑ " + root.rate(root.latest.up)
    }
}
