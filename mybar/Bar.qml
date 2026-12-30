// Bar.qml
// Top panel bar — one instance is created per screen via Variants in shell.qml.

import Quickshell
import QtQuick
import QtQuick.Layouts
import "./widgets"

PanelWindow {
    id: root

    // Provided by Variants in shell.qml — the screen this bar lives on
    required property var modelData
    required property Theme theme
    required property bool showVitals
    screen: modelData

    anchors {
        left:  true
        right: true
        top:   true
    }

    implicitHeight: 36

    // Gap kept free in the middle of the bar. The built-in MacBook panel has a
    // notch about 13% of its width; other screens only need normal spacing.
    readonly property real centerGap: modelData.name.startsWith("eDP") ? width * 0.135 : 4

    // Bar background uses the theme's on_primary (typically dark)
    color: theme.surface

    // ── Layout ──────────────────────────────────────────────────────────────
    // Three sections: left, center, right.
    // Center widgets sit on either side of the notch (see centerGap).
    Item {
        anchors {
            fill:        parent
            leftMargin:  4
            rightMargin: 4
        }

        // ── Left ────────────────────────────────────────────────────────────
        Row {
            anchors {
                left:           parent.left
                verticalCenter: parent.verticalCenter
            }
            spacing: 4

            Workspaces {
                height: root.height
                screen: root.modelData
                theme:  root.theme
            }
        }

        // ── Center ──────────────────────────────────────────────────────────
        Clock {
            anchors {
                right:       parent.horizontalCenter
                rightMargin: root.centerGap / 2
            }
            height: root.height
            theme:  root.theme
        }

        MemoryWidget {
            anchors {
                left:       parent.horizontalCenter
                leftMargin: root.centerGap / 2
            }
            height: root.height
            theme:  root.theme
            expanded: root.showVitals
            availableWidth: controls.x - x - 4
        }

        // ── Right ───────────────────────────────────────────────────────────
        Row {
            id: controls
            anchors {
                right:          parent.right
                verticalCenter: parent.verticalCenter
            }
            spacing: 4

            UpdatesWidget {
                height: root.height
                theme:  root.theme
            }

            SoundWidget {
                height: root.height
                theme:  root.theme
            }

            NetworkWidget {
                height: root.height
                theme:  root.theme
            }

            BatteryWidget {
                height: root.height
                theme:  root.theme
            }

            PowerWidget {
                height: root.height
                theme:  root.theme
            }
        }
    }
}
