// MemoryWidget.qml — RAM usage pill + per-process breakdown tooltip on hover

import QtQuick

Item {
    id: root
    required property var theme
    required property bool expanded
    required property real availableWidth

    readonly property real collapsedWidth: label.implicitWidth + 24
    implicitWidth:  expanded ? Math.max(0, Math.min(availableWidth, 464)) : collapsedWidth
    implicitHeight: parent.height

    readonly property string _value: SystemStatus.vitals.text ?? "..."
    readonly property var    _procs: SystemStatus.processes.value

    readonly property real _maxPct: _procs.length > 0 ? Math.max(..._procs.map(p => p.pct)) : 1

    // Refresh every 3 s while tooltip is visible
    Timer {
        interval: 3000
        running:  memTip.visible
        repeat:   true
        triggeredOnStart: true
        onTriggered: SystemStatus.processes.refresh()
    }

    // ── Pill ─────────────────────────────────────────────────────────────────
    Rectangle {
        anchors { fill: parent; topMargin: 4; bottomMargin: 4 }
        radius:       8
        color:        theme.a(theme.primary, 0.06)
        border.color: theme.a(theme.primary, 0.14)
        border.width: 1
    }

    Text {
        id: label
        visible: !root.expanded
        anchors.centerIn: parent
        text:           root._value
        font.family:    "Fira Sans"
        font.pixelSize: 13
        font.weight:    Font.DemiBold
        color:          theme.a(theme.primary, 0.90)
    }

    Loader {
        anchors.centerIn: parent
        active: root.expanded
        width: Math.max(0, root.width - 20)
        height: 24
        sourceComponent: Vitals {
            theme: root.theme
            history: SystemStatus.history
        }
    }

    // Expanding under the pointer should not open the process popup.
    Item {
        id: ramHover
        width: Math.min(root.width, root.collapsedWidth)
        height: root.height

        HoverHandler {
            onHoveredChanged: hovered ? memTip.show() : memTip.hide()
        }
    }

    // ── Memory tooltip ────────────────────────────────────────────────────────
    TooltipContainer {
        id: memTip
        theme:      root.theme
        targetItem: ramHover


        Column {
            width:   260
            spacing: 6

            // Header
            Text {
                width:          parent.width
                text:           "Top process groups"
                font.family:    "Fira Sans"
                font.pixelSize: 11
                font.weight:    Font.DemiBold
                color:          theme.a(theme.primary, 0.55)
            }

            // Process rows
            Repeater {
                model: root._procs

                Item {
                    width:  parent.width
                    height: 18

                    // Name
                    Text {
                        id: procName
                        anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                        width:          100
                        text:           modelData.name
                        elide:          Text.ElideRight
                        font.family:    "Fira Sans"
                        font.pixelSize: 12
                        color:          theme.a(theme.primary, 0.85)
                    }

                    // Bar track
                    Rectangle {
                        id: barTrack
                        anchors {
                            left:           procName.right
                            leftMargin:     6
                            verticalCenter: parent.verticalCenter
                        }
                        width:  80; height: 4; radius: 2
                        color:  theme.a(theme.primary, 0.15)

                        Rectangle {
                            // scale relative to the top consumer in the list
                            width:  Math.round(parent.width * Math.min(modelData.pct / root._maxPct, 1))
                            height: parent.height
                            radius: parent.radius
                            color:  theme.a(theme.primary, 0.7)
                        }
                    }

                    // MB value
                    Text {
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        text:           modelData.mb + " MB"
                        font.family:    "Fira Sans"
                        font.pixelSize: 11
                        color:          theme.a(theme.primary, 0.6)
                    }
                }
            }
        }
    }
}
