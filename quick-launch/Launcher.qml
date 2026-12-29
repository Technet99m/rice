// Launcher.qml — the search window

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "lib/calc.mjs" as Calc

PanelWindow {
    id: root

    required property var theme
    required property var store

    // ── Tweak these ───────────────────────────────────────────────────────────
    readonly property int  maxRows:   8
    readonly property int  rowHeight: 44
    readonly property int  padding:   8
    readonly property real bgOpacity: 0.65

    property bool shown: false

    // Interfaces are listed once each time the window opens, when an address or "dhcp" is typed
    property bool _interfacesListed: false

    // The calculation or address changes first, if there are any, then matching apps
    function results(text) {
        const answer = Calc.calculate(text)
        const forced = text.trim()[0] === "="
        const rows = forced ? [] : store.search(text).map(app => ({
            kind: "app", title: app.name, detail: "", icon: app.icon, app: app
        }))
        if (answer)
            rows.unshift({ kind: "answer", title: answer.display, detail: "Enter to copy", glyph: "\uf1ec", value: answer.value })
        return store.addressChanges(text).map(change => ({
            kind:   "address",
            title:  (change.cidr === "dhcp" ? "Use DHCP" : "Set " + change.cidr) + " on " + change.interface.device,
            detail: change.interface.name + (change.interface.state === "unavailable" ? " (no cable)" : "")
                + (change.cidr === "dhcp" ? "" : " · " + (change.gateway ? "gateway " + change.gateway : "no gateway")),
            glyph:  change.interface.type === "wifi" ? "\uf1eb" : "\udb80\ude00",
            change: change
        })).concat(rows)
    }

    function open() {
        const monitor = Hyprland.focusedMonitor
        const target = monitor ? Quickshell.screens.find(s => s.name === monitor.name) : undefined
        if (target) screen = target
        store.refresh()
        _interfacesListed = false
        input.clear()
        list.currentIndex = 0
        list.positionViewAtBeginning()
        shown = true
        input.forceActiveFocus()
    }

    function close() {
        shown = false
    }

    function toggle() {
        if (shown) close()
        else open()
    }

    function activate(row) {
        if (!row) return
        if (row.kind === "answer") store.copy(row.value)
        else if (row.kind === "address") store.setAddress(row.change)
        else store.launch(row.app)
        // Last: closing empties the list, which destroys the row that was clicked
        close()
    }

    function move(step) {
        if (list.count > 0)
            list.currentIndex = (list.currentIndex + step + list.count) % list.count
    }

    visible: shown
    color:   "transparent"

    WlrLayershell.layer:         WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace:     "quick-launch"

    anchors.top:   true
    margins.top:   screen ? Math.round(screen.height * 0.2) : 200
    exclusiveZone: 0

    // The window keeps its full height so that typing never resizes the surface
    implicitWidth:  640
    implicitHeight: searchBar.height + 1 + maxRows * rowHeight + padding * 2
    // Clicks below a short list go to whatever is behind it
    mask: Region { item: card }

    // Close on a click anywhere else
    HyprlandFocusGrab {
        windows: [root]
        active:  root.shown
        onCleared: root.close()
    }

    Rectangle {
        id: card
        width:  parent.width
        height: searchBar.height + (list.count > 0 ? 1 + list.height + root.padding * 2 : 0)
        radius: 16
        color:  root.theme.a(root.theme.surface, root.bgOpacity)
        border.color: root.theme.a(root.theme.primary, 0.22)
        border.width: 1

        // ── Search field ──────────────────────────────────────────────────────
        Item {
            id: searchBar
            width:  parent.width
            height: 56

            Text {
                id: glyph
                anchors { left: parent.left; leftMargin: 20; verticalCenter: parent.verticalCenter }
                text:           "\uf002"
                font.family:    "FiraCode Nerd Font Mono"
                font.pixelSize: 18
                color:          root.theme.a(root.theme.primary, 0.55)
            }

            TextInput {
                id: input
                anchors {
                    left: glyph.right; leftMargin: 14
                    right: parent.right; rightMargin: 20
                    verticalCenter: parent.verticalCenter
                }
                focus:             true
                clip:              true
                font.family:       "Fira Sans"
                font.pixelSize:    18
                color:             root.theme.primary
                selectionColor:    root.theme.accent
                selectedTextColor: root.theme.surface

                onTextChanged: {
                    list.currentIndex = 0
                    if (!root._interfacesListed && root.store.wantsInterfaces(text)) {
                        root._interfacesListed = true
                        root.store.refreshInterfaces()
                    }
                }

                Keys.onPressed: event => {
                    const ctrl = event.modifiers & Qt.ControlModifier
                    event.accepted = true
                    if (event.key === Qt.Key_Escape) root.close()
                    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) root.activate(list.model[list.currentIndex])
                    else if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab || (ctrl && (event.key === Qt.Key_N || event.key === Qt.Key_J))) root.move(1)
                    else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab || (ctrl && (event.key === Qt.Key_P || event.key === Qt.Key_K))) root.move(-1)
                    else event.accepted = false
                }

                Text {
                    visible:        input.text === ""
                    text:           "Search apps or calculate…"
                    font:           input.font
                    color:          root.theme.a(root.theme.primary, 0.40)
                }
            }
        }

        Rectangle {
            visible: list.count > 0
            anchors.top: searchBar.bottom
            width:   parent.width
            height:  1
            color:   root.theme.a(root.theme.primary, 0.12)
        }

        // ── Results ───────────────────────────────────────────────────────────
        ListView {
            id: list
            anchors {
                top: searchBar.bottom; topMargin: root.padding + 1
                left: parent.left; leftMargin: root.padding
                right: parent.right; rightMargin: root.padding
            }
            height: Math.min(count, root.maxRows) * root.rowHeight
            clip:   true
            model:  root.shown ? root.results(input.text) : []

            boundsBehavior:        Flickable.StopAtBounds
            highlightMoveDuration: 0

            delegate: Rectangle {
                id: row
                required property var modelData
                required property int index

                readonly property bool current:  ListView.isCurrentItem
                readonly property bool isAnswer: modelData.kind === "answer"
                readonly property string glyph:  modelData.glyph || ""

                width:  ListView.view.width
                height: root.rowHeight
                radius: 10
                color:  root.theme.a(root.theme.primary, current ? 0.16 : 0)

                Item {
                    id: iconBox
                    anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                    width: 26; height: 26

                    Image {
                        anchors.fill: parent
                        visible:      row.glyph === ""
                        asynchronous: true
                        sourceSize:   Qt.size(width, height)
                        source: {
                            const icon = row.modelData.icon
                            if (row.glyph !== "") return ""
                            if (icon[0] === "/") return "file://" + icon
                            return Quickshell.iconPath(icon, "application-x-executable")
                        }
                    }
                    Text {
                        anchors.centerIn: parent
                        visible:        row.glyph !== ""
                        text:           row.glyph
                        font.family:    "FiraCode Nerd Font Mono"
                        font.pixelSize: 20
                        color:          root.theme.accent
                    }
                }

                Text {
                    anchors {
                        left: iconBox.right; leftMargin: 14
                        right: detail.left; rightMargin: 12
                        verticalCenter: parent.verticalCenter
                    }
                    text:           row.modelData.title
                    textFormat:     Text.PlainText
                    elide:          Text.ElideRight
                    font.family:    "Fira Sans"
                    font.pixelSize: row.isAnswer ? 18 : 15
                    font.weight:    row.isAnswer ? Font.DemiBold : Font.Normal
                    color:          row.isAnswer ? root.theme.accent : root.theme.primary
                }

                Text {
                    id: detail
                    anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                    width:          Math.min(implicitWidth, 300)
                    text:           row.modelData.detail
                    textFormat:     Text.PlainText
                    elide:          Text.ElideRight
                    font.family:    "Fira Sans"
                    font.pixelSize: 12
                    color:          root.theme.a(root.theme.primary, 0.55)
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape:  Qt.PointingHandCursor
                    // Not onEntered: a list that opens under the pointer must not steal the selection
                    onPositionChanged: list.currentIndex = row.index
                    onClicked:         root.activate(row.modelData)
                }
            }
        }
    }
}
