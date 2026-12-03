import QtQuick
import Quickshell.Hyprland
import Quickshell.Io
import ".."

// Displays the active Hyprland keyboard layout (for example, US or GB).
Rectangle {
    id: root

    property color fgColor: Theme.foreground
    property color hoverColor: Theme.alpha(Theme.foreground, 0.08)
    property string layoutName: "--"
    property string responseBuffer: ""

    implicitWidth: layoutRow.implicitWidth + 14
    width: implicitWidth
    height: Theme.barHeight
    radius: Theme.moduleRadius
    color: hoverHandler.hovered ? hoverColor : "transparent"

    function shortName(value) {
        const name = String(value || "").trim();
        if (!name) return "--";
        const match = /\(([^,)]+)/.exec(name);
        return (match ? match[1] : name).trim().slice(0, 2).toUpperCase();
    }

    function loadDevices(devices) {
        let selected = "";
        for (let i = 0; i < (devices || []).length; i++) {
            const device = devices[i];
            if (!device || !device.active_keymap) continue;
            if (device.main) { selected = device.active_keymap; break; }
            if (!selected) selected = device.active_keymap;
        }
        if (selected) layoutName = shortName(selected);
    }

    Socket {
        id: devicesSocket
        path: Hyprland.requestSocketPath
        connected: true
        parser: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                root.responseBuffer += data + "\n";
                try {
                    const response = JSON.parse(root.responseBuffer);
                    root.loadDevices(response.keyboards || []);
                    root.responseBuffer = "";
                    devicesSocket.connected = false;
                } catch (e) {}
            }
        }
        onConnectionStateChanged: if (connected) {
            root.responseBuffer = "";
            write("j/devices");
            flush();
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name !== "activelayout") return;
            const comma = String(event.data || "").indexOf(",");
            if (comma < 0) return;
            root.layoutName = root.shortName(String(event.data).slice(comma + 1));
        }
    }

    Row {
        id: layoutRow
        anchors.centerIn: parent
        spacing: 4

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "󰌌"
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.primary
        }

        Text {
            id: layoutText
            anchors.verticalCenter: parent.verticalCenter
            text: root.layoutName
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
            color: root.fgColor
        }
    }

    HoverHandler {
        id: hoverHandler
        cursorShape: Qt.PointingHandCursor
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: false
        cursorShape: Qt.PointingHandCursor
        onClicked: if (typeof ShellState.switchKeyboardLayout === "function") ShellState.switchKeyboardLayout()
    }
}
