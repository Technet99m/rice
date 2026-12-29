// quick-nm/shell.qml — nmcli GUI popup
// Views: "main" (wifi list + connections), "connect" (wifi password), "edit" (IP config)

import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

ShellRoot {
    id: root

    // ── Theme ──────────────────────────────────────────────────────────────────
    Theme { id: theme }
    // Above the dim overlay's 0.55, so a blur rule can tell the card from the overlay
    readonly property real bgOpacity: 0.65

    // ── State ──────────────────────────────────────────────────────────────────
    property bool   wifiEnabled:      false
    property var    wifiNetworks:     []
    property var    connections:      []
    property string view:             "main"   // "main" | "connect" | "edit" | "rename"
    onViewChanged: if (view === "main") keyNav.forceActiveFocus()
    property var    connectTarget:    null      // { ssid, security }
    property var    editTarget:       null      // { name, type, device, active }
    property var    renameTarget:     null      // { name, type, device, active }
    property string statusMsg:        ""
    property bool   statusOk:         true
    property bool   busy:             false

    // ── Keyboard nav state ────────────────────────────────────────────────────
    property string focusedSection:   "wifi"   // "wifi" | "connections"
    property int    focusedWifiIdx:   0
    property int    focusedConnIdx:   0

    readonly property var activeConns: connections.filter(c => c.active)

    function navClamp() {
        const wc = wifiNetworks.length
        const cc = activeConns.length
        if (focusedSection === "wifi") {
            if (!wifiEnabled || wc === 0) { focusedSection = "connections"; focusedConnIdx = 0; return }
            if (focusedWifiIdx >= wc) focusedWifiIdx = Math.max(0, wc - 1)
        } else {
            if (cc === 0 && wifiEnabled && wc > 0) { focusedSection = "wifi"; focusedWifiIdx = 0; return }
            if (focusedConnIdx >= cc) focusedConnIdx = Math.max(0, cc - 1)
        }
    }

    onWifiNetworksChanged: navClamp()
    onConnectionsChanged:  navClamp()

    // ── Script paths (resolved relative to shell.qml, same as theme-switch) ──
    readonly property string _listWifi:    String(Qt.resolvedUrl("scripts/list-wifi.sh")).replace("file://", "")
    readonly property string _getConns:    String(Qt.resolvedUrl("scripts/get-connections.sh")).replace("file://", "")
    readonly property string _connectWifi: String(Qt.resolvedUrl("scripts/connect-wifi.sh")).replace("file://", "")
    readonly property string _editConn:    String(Qt.resolvedUrl("scripts/edit-connection.sh")).replace("file://", "")
    readonly property string _renameConn:  String(Qt.resolvedUrl("scripts/rename-connection.sh")).replace("file://", "")
    readonly property string _scanWifi:    String(Qt.resolvedUrl("scripts/scan-wifi.sh")).replace("file://", "")

    // ── Data processes ────────────────────────────────────────────────────────
    Process {
        id: wifiProc
        property string _buf: ""
        command: ["bash", root._listWifi]
        stdout: SplitParser { onRead: data => wifiProc._buf += data }
        onRunningChanged: {
            if (running) return
            try {
                const d = JSON.parse(wifiProc._buf.trim())
                root.wifiEnabled  = d.enabled  ?? false
                root.wifiNetworks = d.networks  ?? []
            } catch(e) {}
            _buf = ""
        }
    }

    Process {
        id: connProc
        property string _buf: ""
        command: ["bash", root._getConns]
        stdout: SplitParser { onRead: data => connProc._buf += data }
        onRunningChanged: {
            if (running) return
            try { root.connections = JSON.parse(connProc._buf.trim()) } catch(e) {}
            _buf = ""
        }
    }

    property bool scanning: false

    Process {
        id: scanProc
        property string _buf: ""
        command: ["bash", root._scanWifi]
        stdout: SplitParser { onRead: data => scanProc._buf += data }
        onRunningChanged: {
            if (running) return
            root.scanning = false
            try {
                const d = JSON.parse(scanProc._buf.trim())
                root.wifiEnabled  = d.enabled  ?? false
                root.wifiNetworks = d.networks  ?? []
            } catch(e) {}
            _buf = ""
        }
    }

    function scan() {
        if (scanProc.running) return
        root.scanning = true
        scanProc._buf = ""
        scanProc.running = true
    }

    function refresh() {
        wifiProc._buf = ""
        connProc._buf = ""
        wifiProc.running = true
        connProc.running = true
    }

    Component.onCompleted: refresh()

    // ── Action processes ──────────────────────────────────────────────────────
    Process {
        id: actionProc
        property string _buf: ""
        stdout: SplitParser { onRead: data => actionProc._buf += data }
        onRunningChanged: {
            if (running) { root.busy = true; return }
            root.busy = false
            try {
                const r = JSON.parse(actionProc._buf.trim())
                root.statusOk  = r.success
                root.statusMsg = r.message
            } catch(e) { root.statusOk = false; root.statusMsg = "Unexpected error" }
            _buf = ""
            root.view = "main"
            root.refresh()
            statusTimer.restart()
        }
    }

    Timer {
        id: statusTimer
        interval: 5000
        onTriggered: root.statusMsg = ""
    }

    // ── Helper: run an action command ─────────────────────────────────────────
    function runAction(cmd) {
        if (actionProc.running) return
        actionProc._buf = ""
        actionProc.command = cmd
        actionProc.running = true
    }

    // ── Helper: compute CIDR preview text ─────────────────────────────────────
    function cidrPreview(cidr) {
        const m = cidr.match(/^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})\/(\d{1,2})$/)
        if (!m) return ""
        const parts  = [+m[1], +m[2], +m[3], +m[4]]
        const prefix = +m[5]
        if (parts.some(p => p > 255) || prefix < 1 || prefix > 30) return ""
        const maskN = (0xFFFFFFFF << (32 - prefix)) >>> 0
        const mask  = [(maskN >>> 24) & 0xFF, (maskN >>> 16) & 0xFF, (maskN >>> 8) & 0xFF, maskN & 0xFF]
        const net   = parts.map((p, i) => p & mask[i])
        const gw    = [...net]; gw[3] = 1
        return `IP: ${parts.join('.')}   Gateway: ${gw.join('.')}   Mask: ${mask.join('.')}`
    }

    // ── Color helpers ─────────────────────────────────────────────────────────
    function pc(a) { return Qt.rgba(theme.primary.r, theme.primary.g, theme.primary.b, a) }
    function ac(a) { return Qt.rgba(theme.accent.r,  theme.accent.g,  theme.accent.b,  a) }

    // ── Signal strength icon ──────────────────────────────────────────────────
    function wifiIcon(signal) {
        if (signal >= 75) return "\uf1eb"   // full
        if (signal >= 50) return "\uf5a9"   // 3 bars (nf-md-wifi_strength_3)
        if (signal >= 25) return "\uf5a8"   // 2 bars
        return "\uf5a7"                     // 1 bar
    }

    // ── Window ────────────────────────────────────────────────────────────────
    PanelWindow {
        id: win

        WlrLayershell.layer:         WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        WlrLayershell.namespace:     "quick-nm"

        anchors { top: true; bottom: true; left: true; right: true }
        exclusiveZone: -1
        color: "transparent"

        // ── Dim overlay (click to close) ──────────────────────────────────────
        // A thick border around the card and not a full rectangle, which would darken
        // what shows through the card. It reaches 1 px under the card's edge.
        Rectangle {
            anchors.centerIn: card
            width:  card.width  - 2 + 2 * border.width
            height: card.height - 2 + 2 * border.width
            radius: card.radius - 1 + border.width
            color:  "transparent"
            border.color: Qt.rgba(0, 0, 0, 0.55)
            border.width: Math.max(win.width, win.height)
        }
        MouseArea {
            anchors.fill: parent
            onClicked: Qt.quit()
        }

        // ── Card ──────────────────────────────────────────────────────────────
        Rectangle {
            id: card
            anchors.centerIn: parent
            width:  500
            height: Math.min(cardCol.implicitHeight + 32, win.height - 80)
            color:  theme.a(theme.surface, root.bgOpacity)
            radius: 16
            clip:   true
            border.color: root.pc(0.18)
            border.width: 1

            Behavior on height { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

            // Prevent dim-bg from catching clicks on the card
            MouseArea { anchors.fill: parent }

            Column {
                id: cardCol
                anchors { top: parent.top; left: parent.left; right: parent.right; margins: 16 }
                spacing: 0

                // ── Header ────────────────────────────────────────────────────
                Item {
                    width:  parent.width
                    height: 44

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: {
                            if (root.view === "connect") return "Connect: " + (root.connectTarget ? root.connectTarget.ssid : "")
                            if (root.view === "edit")    return "Edit: "    + (root.editTarget    ? root.editTarget.name   : "")
                            if (root.view === "rename")  return "Rename: "  + (root.renameTarget  ? root.renameTarget.name : "")
                            return "quick-nm"
                        }
                        font.family:    "Fira Sans"
                        font.pixelSize: 16
                        font.weight:    Font.Bold
                        color:          theme.primary
                        elide:          Text.ElideRight
                        width:          parent.width - 80
                    }

                    Row {
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        spacing: 6

                        // Back button (non-main views)
                        Rectangle {
                            visible: root.view !== "main"
                            width:  72; height: 28; radius: 6
                            color: backMa.containsMouse ? root.pc(0.18) : root.pc(0.08)
                            Behavior on color { ColorAnimation { duration: 100 } }
                            Text {
                                anchors.centerIn: parent
                                text: "\uf060  Back"
                                font.family:    "FiraCode Nerd Font Mono"
                                font.pixelSize: 12
                                color:          theme.primary
                            }
                            MouseArea {
                                id: backMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape:  Qt.PointingHandCursor
                                onClicked: { root.view = "main"; root.connectTarget = null; root.editTarget = null; root.renameTarget = null }
                            }
                        }

                        // Close ×
                        Rectangle {
                            width: 28; height: 28; radius: 6
                            color: closeMa.containsMouse ? root.ac(0.25) : root.pc(0.08)
                            Behavior on color { ColorAnimation { duration: 100 } }
                            Text {
                                anchors.centerIn: parent
                                text:           "\uf00d"
                                font.family:    "FiraCode Nerd Font Mono"
                                font.pixelSize: 14
                                color:          closeMa.containsMouse ? theme.accent : theme.primary
                                Behavior on color { ColorAnimation { duration: 100 } }
                            }
                            MouseArea {
                                id: closeMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape:  Qt.PointingHandCursor
                                onClicked:    Qt.quit()
                            }
                        }
                    }
                }

                // ── Status bar ────────────────────────────────────────────────
                Rectangle {
                    width:   parent.width
                    height:  root.statusMsg !== "" ? statusTxt.implicitHeight + 14 : 0
                    radius:  6
                    visible: root.statusMsg !== ""
                    color:   root.statusOk ? Qt.rgba(0.18, 0.78, 0.42, 0.14) : Qt.rgba(0.88, 0.28, 0.28, 0.14)
                    border.color: root.statusOk ? Qt.rgba(0.18, 0.78, 0.42, 0.35) : Qt.rgba(0.88, 0.28, 0.28, 0.35)
                    border.width: 1
                    clip: true
                    Behavior on height { NumberAnimation { duration: 120 } }

                    Text {
                        id: statusTxt
                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 10 }
                        text:           root.statusMsg
                        wrapMode:       Text.WordWrap
                        font.family:    "Fira Sans"
                        font.pixelSize: 12
                        color:          root.statusOk ? "#52e08a" : "#ff6b6b"
                    }
                }

                // ── Busy indicator ────────────────────────────────────────────
                Item {
                    width: parent.width; height: root.busy ? 32 : 0
                    clip: true
                    Behavior on height { NumberAnimation { duration: 120 } }
                    Row {
                        anchors.centerIn: parent
                        spacing: 8
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text:           "\uf110"
                            font.family:    "FiraCode Nerd Font Mono"
                            font.pixelSize: 13
                            color:          root.pc(0.65)
                            RotationAnimator on rotation {
                                from: 0; to: 360; duration: 1000
                                loops: Animation.Infinite; running: root.busy
                            }
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text:           "Working…"
                            font.family:    "Fira Sans"
                            font.pixelSize: 13
                            color:          root.pc(0.65)
                        }
                    }
                }

                // ══════════════════════════════════════════════════════════════
                // MAIN VIEW
                // ══════════════════════════════════════════════════════════════
                Column {
                    visible: root.view === "main"
                    width:   parent.width
                    spacing: 0

                    // ── WiFi section ──────────────────────────────────────────
                    Column {
                        visible: root.wifiEnabled
                        width:   parent.width
                        spacing: 0

                        // Section label + Scan button
                        Item {
                            width: parent.width; height: 36
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text:           "Wi-Fi Networks"
                                font.family:    "Fira Sans"
                                font.pixelSize: 12
                                font.weight:    Font.DemiBold
                                color:          root.pc(0.55)
                            }
                            Rectangle {
                                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                width:  scanLbl.implicitWidth + 16; height: 22; radius: 5
                                color:  scanMa.containsMouse ? root.pc(0.18) : root.pc(0.08)
                                Behavior on color { ColorAnimation { duration: 100 } }
                                Text {
                                    id:             scanLbl
                                    anchors.centerIn: parent
                                    text:           root.scanning ? "Scanning…" : "Scan"
                                    font.family:    "Fira Sans"
                                    font.pixelSize: 11
                                    color:          root.pc(root.scanning ? 0.40 : 0.75)
                                }
                                MouseArea {
                                    id:           scanMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape:  Qt.PointingHandCursor
                                    enabled:      !root.scanning
                                    onClicked:    root.scan()
                                }
                            }
                        }

                        // Scrollable network list (max 220 px tall)
                        Item {
                            width:  parent.width
                            height: Math.min(wifiCol.implicitHeight, 220)

                            Flickable {
                                anchors.fill: parent
                                contentHeight: wifiCol.implicitHeight
                                clip:          true

                                Column {
                                    id: wifiCol
                                    width:   parent.width
                                    spacing: 2

                                    Repeater {
                                        model: root.wifiNetworks
                                        delegate: Rectangle {
                                            required property var  modelData
                                            required property int  index

                                            readonly property bool kbFocus: root.view === "main"
                                                && root.focusedSection === "wifi"
                                                && root.focusedWifiIdx === index

                                            width:  wifiCol.width
                                            height: 40
                                            radius: 8
                                            color:  modelData.active
                                                ? root.pc(0.14)
                                                : (wifiItemMa.containsMouse ? root.pc(0.08) : "transparent")
                                            border.color: kbFocus      ? root.pc(0.70)
                                                        : modelData.active ? root.pc(0.28) : "transparent"
                                            border.width: 1
                                            Behavior on color        { ColorAnimation { duration: 100 } }
                                            Behavior on border.color { ColorAnimation { duration: 100 } }

                                            Row {
                                                anchors { left: parent.left; right: parent.right;
                                                          verticalCenter: parent.verticalCenter;
                                                          leftMargin: 10; rightMargin: 10 }
                                                spacing: 8

                                                // SSID
                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text:           modelData.ssid
                                                    font.family:    "Fira Sans"
                                                    font.pixelSize: 13
                                                    font.weight:    modelData.active ? Font.DemiBold : Font.Normal
                                                    color:          theme.primary
                                                    elide:          Text.ElideRight
                                                    width:          260
                                                }

                                                // Lock icon (secured)
                                                Text {
                                                    visible:        modelData.security !== ""
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text:           "\uf023"
                                                    font.family:    "FiraCode Nerd Font Mono"
                                                    font.pixelSize: 11
                                                    color:          root.pc(0.45)
                                                }

                                                // Signal %
                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text:           modelData.signal + "%"
                                                    font.family:    "Fira Sans"
                                                    font.pixelSize: 11
                                                    color:          root.pc(0.50)
                                                    width:          36
                                                    horizontalAlignment: Text.AlignRight
                                                }

                                                // Connected checkmark
                                                Text {
                                                    visible:        modelData.active
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text:           "\uf00c"
                                                    font.family:    "FiraCode Nerd Font Mono"
                                                    font.pixelSize: 13
                                                    color:          "#52e08a"
                                                }

                                                // Connect button (not connected)
                                                Rectangle {
                                                    visible:        !modelData.active
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width:  60; height: 24; radius: 5
                                                    color:  connBtnMa.containsMouse ? root.pc(0.22) : root.pc(0.10)
                                                    Behavior on color { ColorAnimation { duration: 100 } }
                                                    Text {
                                                        anchors.centerIn: parent
                                                        text:           "Connect"
                                                        font.family:    "Fira Sans"
                                                        font.pixelSize: 11
                                                        color:          theme.primary
                                                    }
                                                    MouseArea {
                                                        id:          connBtnMa
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape:  Qt.PointingHandCursor
                                                        onClicked: {
                                                            root.connectTarget = modelData
                                                            const saved = root.connections.some(
                                                                c => c.type === "wifi" && c.ssid === modelData.ssid
                                                            )
                                                            if (modelData.security === "" || saved) {
                                                                // Open or already-saved — connect directly
                                                                root.runAction(["bash", root._connectWifi, modelData.ssid])
                                                            } else {
                                                                root.view = "connect"
                                                            }
                                                        }
                                                    }
                                                }
                                            }

                                            MouseArea {
                                                id:           wifiItemMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                // Don't interfere with child buttons
                                                z: -1
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Separator
                        Rectangle {
                            width:  parent.width; height: 1
                            color:  root.pc(0.10)
                            visible: root.connections.length > 0
                        }
                    }

                    // ── Connections section ───────────────────────────────────
                    Item {
                        width: parent.width; height: 36
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text:           "Connections"
                            font.family:    "Fira Sans"
                            font.pixelSize: 12
                            font.weight:    Font.DemiBold
                            color:          root.pc(0.55)
                        }
                    }

                    Item {
                        width:  parent.width
                        height: Math.min(connCol.implicitHeight, 220)

                        Flickable {
                            anchors.fill: parent
                            contentHeight: connCol.implicitHeight
                            clip:          true

                        Column {
                            id: connCol
                            width:   parent.width
                            spacing: 2

                        Repeater {
                            model: root.connections.filter(c => c.active)
                            delegate: Rectangle {
                                required property var modelData
                                required property int index

                                readonly property bool kbFocus: root.view === "main"
                                    && root.focusedSection === "connections"
                                    && root.focusedConnIdx === index

                                width:  parent.width
                                height: 40
                                radius: 8
                                color:        connRowMa.containsMouse ? root.pc(0.08) : "transparent"
                                border.color: kbFocus ? root.pc(0.70) : "transparent"
                                border.width: 1
                                Behavior on color        { ColorAnimation { duration: 100 } }
                                Behavior on border.color { ColorAnimation { duration: 100 } }

                                Row {
                                    anchors { left: parent.left; right: parent.right;
                                              verticalCenter: parent.verticalCenter;
                                              leftMargin: 10; rightMargin: 10 }
                                    spacing: 8

                                    // Type icon
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text:           modelData.type === "wifi" ? "\uf1eb" : "\uDB80\uDE00"
                                        font.family:    "FiraCode Nerd Font Mono"
                                        font.pixelSize: 16
                                        color:          modelData.active ? theme.primary : root.pc(0.55)
                                    }

                                    // Connection name
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text:           modelData.name
                                        font.family:    "Fira Sans"
                                        font.pixelSize: 13
                                        font.weight:    Font.Normal
                                        color:          theme.primary
                                        elide:          Text.ElideRight
                                        width:          280
                                    }

                                    // Edit button
                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width:  editLabel.implicitWidth + 20
                                        height: 26; radius: 5
                                        color:  editBtnMa.containsMouse ? root.pc(0.22) : root.pc(0.10)
                                        Behavior on color { ColorAnimation { duration: 100 } }
                                        Text {
                                            id:             editLabel
                                            anchors.centerIn: parent
                                            text:           "Edit"
                                            font.family:    "Fira Sans"
                                            font.pixelSize: 12
                                            color:          theme.primary
                                        }
                                        MouseArea {
                                            id:           editBtnMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape:  Qt.PointingHandCursor
                                            onClicked: {
                                                root.editTarget = modelData
                                                root.view = "edit"
                                            }
                                        }
                                    }

                                    // Rename button (non-wifi only)
                                    Rectangle {
                                        visible:        modelData.type !== "wifi"
                                        anchors.verticalCenter: parent.verticalCenter
                                        width:  renameLabel.implicitWidth + 20
                                        height: 26; radius: 5
                                        color:  renameBtnMa.containsMouse ? root.pc(0.22) : root.pc(0.10)
                                        Behavior on color { ColorAnimation { duration: 100 } }
                                        Text {
                                            id:             renameLabel
                                            anchors.centerIn: parent
                                            text:           "Rename"
                                            font.family:    "Fira Sans"
                                            font.pixelSize: 12
                                            color:          theme.primary
                                        }
                                        MouseArea {
                                            id:           renameBtnMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape:  Qt.PointingHandCursor
                                            onClicked: {
                                                root.renameTarget = modelData
                                                root.view = "rename"
                                            }
                                        }
                                    }
                                }

                                MouseArea {
                                    id:           connRowMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    z:            -1
                                }
                            }
                        }
                        } // Column connCol
                        } // Flickable
                    }   // Item

                    Item { width: 1; height: 8 }
                }

                // ══════════════════════════════════════════════════════════════
                // CONNECT VIEW (wifi password)
                // ══════════════════════════════════════════════════════════════
                Column {
                    visible: root.view === "connect"
                    width:   parent.width
                    spacing: 12
                    onVisibleChanged: if (visible) passField.forceActiveFocus()

                    Item { width: 1; height: 4 }

                    // Network info
                    Rectangle {
                        width:  parent.width; height: 52; radius: 8
                        color:  root.pc(0.08)
                        border.color: root.pc(0.14); border.width: 1
                        Row {
                            anchors { left: parent.left; verticalCenter: parent.verticalCenter; leftMargin: 14 }
                            spacing: 10
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text:           "\uf1eb"
                                font.family:    "FiraCode Nerd Font Mono"
                                font.pixelSize: 20
                                color:          theme.primary
                            }
                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 2
                                Text {
                                    text:           root.connectTarget ? root.connectTarget.ssid : ""
                                    font.family:    "Fira Sans"
                                    font.pixelSize: 14
                                    font.weight:    Font.DemiBold
                                    color:          theme.primary
                                }
                                Text {
                                    text:           root.connectTarget ? (root.connectTarget.security || "Open network") : ""
                                    font.family:    "Fira Sans"
                                    font.pixelSize: 11
                                    color:          root.pc(0.55)
                                }
                            }
                        }
                    }

                    // Password label
                    Text {
                        text:           "Password"
                        font.family:    "Fira Sans"
                        font.pixelSize: 13
                        font.weight:    Font.DemiBold
                        color:          root.pc(0.70)
                    }

                    // Password input
                    Rectangle {
                        width:  parent.width; height: 40; radius: 8
                        color:  root.pc(0.06)
                        border.color: passField.activeFocus ? root.pc(0.55) : root.pc(0.18)
                        border.width: 1
                        Behavior on border.color { ColorAnimation { duration: 100 } }

                        TextInput {
                            id:             passField
                            anchors { left: parent.left; right: parent.right;
                                      verticalCenter: parent.verticalCenter; margins: 12 }
                            echoMode:       TextInput.Password
                            font.family:    "Fira Sans"
                            font.pixelSize: 13
                            color:          theme.primary
                            selectionColor: root.pc(0.35)
                            clip:           true
                            Keys.onReturnPressed: doConnect()
                            Keys.onEscapePressed: { root.view = "main"; root.connectTarget = null }
                        }

                        // Placeholder
                        Text {
                            anchors { left: parent.left; verticalCenter: parent.verticalCenter; leftMargin: 12 }
                            text:    "Enter password…"
                            visible: passField.text === "" && !passField.activeFocus
                            font.family:    "Fira Sans"
                            font.pixelSize: 13
                            color:          root.pc(0.30)
                        }
                    }

                    // Connect button
                    Rectangle {
                        width: parent.width; height: 40; radius: 8
                        color: connectMa.containsMouse ? root.ac(0.35) : root.ac(0.22)
                        Behavior on color { ColorAnimation { duration: 100 } }
                        Text {
                            anchors.centerIn: parent
                            text:           root.busy ? "Connecting…" : "\uf1eb  Connect"
                            font.family:    "FiraCode Nerd Font Mono"
                            font.pixelSize: 13
                            font.weight:    Font.DemiBold
                            color:          theme.primary
                        }
                        MouseArea {
                            id:           connectMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape:  Qt.PointingHandCursor
                            enabled:      !root.busy
                            onClicked:    doConnect()
                        }
                    }

                    Item { width: 1; height: 4 }
                }

                // ══════════════════════════════════════════════════════════════
                // EDIT VIEW (IP configuration)
                // ══════════════════════════════════════════════════════════════
                Column {
                    id: editView
                    visible: root.view === "edit"
                    width:   parent.width
                    spacing: 12

                    property bool useDhcp: true

                    // Reset when we enter the edit view
                    onVisibleChanged: if (visible) { useDhcp = true; cidrField.text = ""; editView.forceActiveFocus() }
                    // cidrField gets focus when Static is selected (via staticMa)

                    Keys.onPressed: event => {
                        switch (event.key) {
                        case Qt.Key_Tab:
                        case Qt.Key_Up:
                        case Qt.Key_Down:
                            useDhcp = !useDhcp
                            if (!useDhcp) cidrField.forceActiveFocus()
                            else editView.forceActiveFocus()
                            event.accepted = true; break
                        case Qt.Key_Return:
                        case Qt.Key_Enter:
                            if (!root.busy) doEdit()
                            event.accepted = true; break
                        case Qt.Key_Escape:
                            root.view = "main"; root.editTarget = null
                            event.accepted = true; break
                        }
                    }

                    Item { width: 1; height: 4 }

                    // Connection info card
                    Rectangle {
                        width:  parent.width; height: 52; radius: 8
                        color:  root.pc(0.08)
                        border.color: root.pc(0.14); border.width: 1
                        Row {
                            anchors { left: parent.left; verticalCenter: parent.verticalCenter; leftMargin: 14 }
                            spacing: 10
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text:           root.editTarget
                                                ? (root.editTarget.type === "wifi" ? "\uf1eb" : "\uDB80\uDE00")
                                                : "\uf0e8"
                                font.family:    "FiraCode Nerd Font Mono"
                                font.pixelSize: 20
                                color:          theme.primary
                            }
                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 2
                                Text {
                                    text:           root.editTarget ? root.editTarget.name : ""
                                    font.family:    "Fira Sans"
                                    font.pixelSize: 14
                                    font.weight:    Font.DemiBold
                                    color:          theme.primary
                                    elide:          Text.ElideRight
                                    width:          380
                                }
                                Text {
                                    text:           root.editTarget
                                                    ? (root.editTarget.device !== "" ? "Interface: " + root.editTarget.device : root.editTarget.type)
                                                    : ""
                                    font.family:    "Fira Sans"
                                    font.pixelSize: 11
                                    color:          root.pc(0.55)
                                }
                            }
                        }
                    }

                    // IP mode selector
                    Text {
                        text:           "IP Configuration"
                        font.family:    "Fira Sans"
                        font.pixelSize: 13
                        font.weight:    Font.DemiBold
                        color:          root.pc(0.70)
                    }

                    // DHCP row
                    Rectangle {
                        width:  parent.width; height: 44; radius: 8
                        color:  editView.useDhcp ? root.pc(0.14) : (dhcpMa.containsMouse ? root.pc(0.08) : root.pc(0.04))
                        border.color: editView.useDhcp ? root.pc(0.30) : root.pc(0.10)
                        border.width: 1
                        Behavior on color { ColorAnimation { duration: 100 } }

                        Row {
                            anchors { left: parent.left; verticalCenter: parent.verticalCenter; leftMargin: 14 }
                            spacing: 10
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 18; height: 18; radius: 9
                                color: "transparent"
                                border.color: editView.useDhcp ? theme.accent : root.pc(0.35)
                                border.width: 2
                                Rectangle {
                                    anchors { fill: parent; margins: 4 }
                                    radius: 5
                                    color: editView.useDhcp ? theme.accent : "transparent"
                                }
                            }
                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 1
                                Text {
                                    text:           "DHCP — Automatic"
                                    font.family:    "Fira Sans"
                                    font.pixelSize: 13
                                    font.weight:    editView.useDhcp ? Font.DemiBold : Font.Normal
                                    color:          theme.primary
                                }
                                Text {
                                    text:           "Let the router assign an IP address"
                                    font.family:    "Fira Sans"
                                    font.pixelSize: 11
                                    color:          root.pc(0.50)
                                }
                            }
                        }
                        MouseArea {
                            id: dhcpMa; anchors.fill: parent
                            hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: editView.useDhcp = true
                        }
                    }

                    // Static row
                    Rectangle {
                        width:  parent.width; height: 44; radius: 8
                        color:  !editView.useDhcp ? root.pc(0.14) : (staticMa.containsMouse ? root.pc(0.08) : root.pc(0.04))
                        border.color: !editView.useDhcp ? root.pc(0.30) : root.pc(0.10)
                        border.width: 1
                        Behavior on color { ColorAnimation { duration: 100 } }

                        Row {
                            anchors { left: parent.left; verticalCenter: parent.verticalCenter; leftMargin: 14 }
                            spacing: 10
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 18; height: 18; radius: 9
                                color: "transparent"
                                border.color: !editView.useDhcp ? theme.accent : root.pc(0.35)
                                border.width: 2
                                Rectangle {
                                    anchors { fill: parent; margins: 4 }
                                    radius: 5
                                    color: !editView.useDhcp ? theme.accent : "transparent"
                                }
                            }
                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 1
                                Text {
                                    text:           "Static IP — Manual"
                                    font.family:    "Fira Sans"
                                    font.pixelSize: 13
                                    font.weight:    !editView.useDhcp ? Font.DemiBold : Font.Normal
                                    color:          theme.primary
                                }
                                Text {
                                    text:           "Enter IP address in CIDR notation"
                                    font.family:    "Fira Sans"
                                    font.pixelSize: 11
                                    color:          root.pc(0.50)
                                }
                            }
                        }
                        MouseArea {
                            id: staticMa; anchors.fill: parent
                            hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: { editView.useDhcp = false; cidrField.forceActiveFocus() }
                        }
                    }

                    // CIDR input (visible when static)
                    Column {
                        visible: !editView.useDhcp
                        width:   parent.width
                        spacing: 6

                        Text {
                            text:           "CIDR Address"
                            font.family:    "Fira Sans"
                            font.pixelSize: 12
                            font.weight:    Font.DemiBold
                            color:          root.pc(0.60)
                        }

                        Rectangle {
                            width:  parent.width; height: 40; radius: 8
                            color:  root.pc(0.06)
                            border.color: cidrField.activeFocus ? root.pc(0.55) : root.pc(0.18)
                            border.width: 1
                            Behavior on border.color { ColorAnimation { duration: 100 } }

                            TextInput {
                                id:             cidrField
                                anchors { left: parent.left; right: parent.right;
                                          verticalCenter: parent.verticalCenter; margins: 12 }
                                text:           ""
                                font.family:    "Fira Sans"
                                font.pixelSize: 13
                                color:          theme.primary
                                selectionColor: root.pc(0.35)
                                clip:           true
                                Keys.onReturnPressed: doEdit()
                                Keys.onEscapePressed: { root.view = "main"; root.editTarget = null }
                            }

                            // Placeholder
                            Text {
                                anchors { left: parent.left; verticalCenter: parent.verticalCenter; leftMargin: 12 }
                                text:    "e.g. 192.168.1.10/24"
                                visible: cidrField.text === "" && !cidrField.activeFocus
                                font.family:    "Fira Sans"
                                font.pixelSize: 13
                                color:          root.pc(0.28)
                            }
                        }

                        // Preview (gateway + mask computed live)
                        Text {
                            visible: root.cidrPreview(cidrField.text) !== ""
                            text:    root.cidrPreview(cidrField.text)
                            font.family:    "Fira Sans"
                            font.pixelSize: 11
                            color:          root.pc(0.55)
                        }
                    }

                    // Apply button
                    Rectangle {
                        width: parent.width; height: 40; radius: 8
                        color: applyMa.containsMouse ? root.ac(0.35) : root.ac(0.22)
                        Behavior on color { ColorAnimation { duration: 100 } }
                        Text {
                            anchors.centerIn: parent
                            text:           root.busy ? "Applying…" : "\uf0c7  Apply"
                            font.family:    "FiraCode Nerd Font Mono"
                            font.pixelSize: 13
                            font.weight:    Font.DemiBold
                            color:          theme.primary
                        }
                        MouseArea {
                            id:           applyMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape:  Qt.PointingHandCursor
                            enabled:      !root.busy
                            onClicked:    doEdit()
                        }
                    }

                    Item { width: 1; height: 4 }
                }

                // ══════════════════════════════════════════════════════════════
                // RENAME VIEW
                // ══════════════════════════════════════════════════════════════
                Column {
                    visible: root.view === "rename"
                    width:   parent.width
                    spacing: 12

                    onVisibleChanged: if (visible) { renameField.text = root.renameTarget ? root.renameTarget.name : ""; renameField.forceActiveFocus(); renameField.selectAll() }

                    Item { width: 1; height: 4 }

                    // Connection info
                    Rectangle {
                        width:  parent.width; height: 52; radius: 8
                        color:  root.pc(0.08)
                        border.color: root.pc(0.14); border.width: 1
                        Row {
                            anchors { left: parent.left; verticalCenter: parent.verticalCenter; leftMargin: 14 }
                            spacing: 10
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text:           "\uDB80\uDE00"
                                font.family:    "FiraCode Nerd Font Mono"
                                font.pixelSize: 20
                                color:          theme.primary
                            }
                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 2
                                Text {
                                    text:           root.renameTarget ? root.renameTarget.name : ""
                                    font.family:    "Fira Sans"
                                    font.pixelSize: 14
                                    font.weight:    Font.DemiBold
                                    color:          theme.primary
                                    elide:          Text.ElideRight
                                    width:          380
                                }
                                Text {
                                    text:           root.renameTarget
                                                    ? (root.renameTarget.device !== "" ? "Interface: " + root.renameTarget.device : root.renameTarget.type)
                                                    : ""
                                    font.family:    "Fira Sans"
                                    font.pixelSize: 11
                                    color:          root.pc(0.55)
                                }
                            }
                        }
                    }

                    // New name label
                    Text {
                        text:           "New Name"
                        font.family:    "Fira Sans"
                        font.pixelSize: 13
                        font.weight:    Font.DemiBold
                        color:          root.pc(0.70)
                    }

                    // New name input
                    Rectangle {
                        width:  parent.width; height: 40; radius: 8
                        color:  root.pc(0.06)
                        border.color: renameField.activeFocus ? root.pc(0.55) : root.pc(0.18)
                        border.width: 1
                        Behavior on border.color { ColorAnimation { duration: 100 } }

                        TextInput {
                            id:             renameField
                            anchors { left: parent.left; right: parent.right;
                                      verticalCenter: parent.verticalCenter; margins: 12 }
                            font.family:    "Fira Sans"
                            font.pixelSize: 13
                            color:          theme.primary
                            selectionColor: root.pc(0.35)
                            clip:           true
                            Keys.onReturnPressed: doRename()
                            Keys.onEscapePressed: { root.view = "main"; root.renameTarget = null }
                        }
                    }

                    // Apply button
                    Rectangle {
                        width: parent.width; height: 40; radius: 8
                        color: renameMa.containsMouse ? root.ac(0.35) : root.ac(0.22)
                        Behavior on color { ColorAnimation { duration: 100 } }
                        Text {
                            anchors.centerIn: parent
                            text:           root.busy ? "Renaming…" : "Apply"
                            font.family:    "Fira Sans"
                            font.pixelSize: 13
                            font.weight:    Font.DemiBold
                            color:          theme.primary
                        }
                        MouseArea {
                            id:           renameMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape:  Qt.PointingHandCursor
                            enabled:      !root.busy
                            onClicked:    doRename()
                        }
                    }

                    Item { width: 1; height: 4 }
                }
            }
        }

        // ── Keyboard navigation ───────────────────────────────────────────────
        Item {
            id:           keyNav
            anchors.fill: parent
            focus:        true

            Keys.onPressed: event => {
                // Sub-views: only Escape handled here (TextInputs handle Enter themselves)
                if (root.view !== "main") {
                    if (event.key === Qt.Key_Escape) {
                        root.view = "main"
                        root.editTarget = null; root.connectTarget = null; root.renameTarget = null
                        event.accepted = true
                    }
                    return
                }

                const wc = root.wifiNetworks.length
                const ac = root.activeConns.length

                switch (event.key) {

                // ── Arrow navigation ──────────────────────────────────────────
                case Qt.Key_Up:
                    if (root.focusedSection === "wifi") {
                        if (root.focusedWifiIdx > 0) root.focusedWifiIdx--
                    } else {
                        if (root.focusedConnIdx > 0) {
                            root.focusedConnIdx--
                        } else if (root.wifiEnabled && wc > 0) {
                            root.focusedSection = "wifi"
                            root.focusedWifiIdx = wc - 1
                        }
                    }
                    event.accepted = true; break

                case Qt.Key_Down:
                    if (root.focusedSection === "wifi") {
                        if (root.focusedWifiIdx < wc - 1) {
                            root.focusedWifiIdx++
                        } else if (ac > 0) {
                            root.focusedSection = "connections"
                            root.focusedConnIdx = 0
                        }
                    } else {
                        if (root.focusedConnIdx < ac - 1) root.focusedConnIdx++
                    }
                    event.accepted = true; break

                // ── Enter: connect wifi / edit connection ─────────────────────
                case Qt.Key_Return:
                case Qt.Key_Enter:
                    if (root.busy) { event.accepted = true; break }
                    if (root.focusedSection === "wifi") {
                        const net = root.wifiNetworks[root.focusedWifiIdx]
                        if (!net || net.active) { event.accepted = true; break }
                        root.connectTarget = net
                        const saved = root.connections.some(c => c.type === "wifi" && c.ssid === net.ssid)
                        if (net.security === "" || saved) {
                            root.runAction(["bash", root._connectWifi, net.ssid])
                        } else {
                            root.view = "connect"
                        }
                    } else {
                        const conn = root.activeConns[root.focusedConnIdx]
                        if (!conn) { event.accepted = true; break }
                        root.editTarget = conn
                        root.view = "edit"
                    }
                    event.accepted = true; break

                // ── E: edit focused connection ────────────────────────────────
                case Qt.Key_E:
                    if (root.busy) { event.accepted = true; break }
                    if (root.focusedSection === "connections") {
                        const conn = root.activeConns[root.focusedConnIdx]
                        if (conn) { root.editTarget = conn; root.view = "edit" }
                    }
                    event.accepted = true; break

                // ── R: rename focused non-wifi connection ─────────────────────
                case Qt.Key_R:
                    if (root.busy) { event.accepted = true; break }
                    if (root.focusedSection === "connections") {
                        const conn = root.activeConns[root.focusedConnIdx]
                        if (conn && conn.type !== "wifi") { root.renameTarget = conn; root.view = "rename" }
                    }
                    event.accepted = true; break

                // ── S: scan wifi ──────────────────────────────────────────────
                case Qt.Key_S:
                    root.scan()
                    event.accepted = true; break

                // ── Escape: quit ──────────────────────────────────────────────
                case Qt.Key_Escape:
                    Qt.quit()
                    event.accepted = true; break
                }
            }
        }
    }

    // ── Action functions (kept outside PanelWindow for scope clarity) ──────────
    function doConnect() {
        if (!connectTarget || busy) return
        const args = ["bash", _connectWifi, connectTarget.ssid]
        if (passField.text !== "") args.push(passField.text)
        passField.text = ""
        runAction(args)
    }

    function doEdit() {
        if (!editTarget || busy) return
        const mode = editView.useDhcp ? "dhcp" : cidrField.text.trim()
        if (!editView.useDhcp && mode === "") return
        runAction(["bash", _editConn, editTarget.name, mode])
    }

    function doRename() {
        if (!renameTarget || busy) return
        const newName = renameField.text.trim()
        if (newName === "" || newName === renameTarget.name) return
        runAction(["bash", _renameConn, renameTarget.name, newName])
    }
}
