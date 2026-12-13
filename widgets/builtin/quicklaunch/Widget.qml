import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property var widgetApi: null
    property var widgetMeta: null

    readonly property var api: root.widgetApi
    readonly property bool expanded: api ? !!api.expanded : false
    readonly property real hostHeight: api ? Number(api.height || root.height) : root.height

    readonly property var pal: (api && api.theme) ? api.theme : ({
        foreground: "#eaeaea",
        surface: "#18181b",
        surface_variant: "#27272a",
        on_surface_variant: "#a1a1aa",
        primary: "#60a5fa",
        on_primary: "#09090b",
        secondary: "#818cf8",
        warning: "#f59e0b",
        error: "#ef4444",
        success: "#22c55e",
        outline: "#71717a",
        outline_variant: "#3f3f46",
        fontFamily: "monospace",
        fontSize: 12,
        fontSizeSmall: 11,
        fontScale: 1.0,
        cornerRadius: 4
    })

    function alpha(c, a) {
        return api ? api.alpha(c, a) : c;
    }

    readonly property var apps: [
        { label: "Term",   icon: "󰆍", action: "terminal", cmd: [] },
        { label: "Web",    icon: "󰈹", action: "browser",  cmd: [] },
        { label: "Files",  icon: "󰉋", action: "files",    cmd: [] },
        { label: "Search", icon: "󰍉", action: "cmd",      cmd: ["quickshell", "ipc", "call", "launcher", "toggle", "all"] },
        { label: "Walls",  icon: "󰸉", action: "cmd",      cmd: ["quickshell", "ipc", "call", "wallpaper", "toggle"] },
        { label: "Snip",   icon: "󰄀", action: "cmd",      cmd: ["quickshell", "ipc", "call", "capture", "toggle", "smart"] },
        { label: "Theme",  icon: "󰏘", action: "cmd",      cmd: ["quickshell", "ipc", "call", "theme", "toggle"] },
        { label: "Lock",   icon: "󰌾", action: "cmd",      cmd: ["quickshell", "ipc", "call", "lockscreen", "lock"] }
    ]

    function triggerApp(item) {
        if (!api || !item) return;
        if (item.action === "terminal") api.launchTerminal([]);
        else if (item.action === "browser") api.launchBrowser();
        else if (item.action === "files") api.launchFileManager();
        else if (Array.isArray(item.cmd) && item.cmd.length > 0) api.launchCommand(item.cmd);
    }

    GridLayout {
        anchors.fill: parent
        anchors.margins: 10
        columns: 4
        columnSpacing: 6
        rowSpacing: 6

        Repeater {
            model: root.apps
            delegate: Rectangle {
                id: tile
                required property var modelData
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
                color: tM.containsMouse ? root.alpha(root.pal.primary, 0.2) : root.alpha(root.pal.surface_variant, 0.6)
                border.width: 1
                border.color: tM.containsMouse ? root.pal.primary : root.pal.outline_variant

                Column {
                    anchors.centerIn: parent
                    spacing: 2
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: String(tile.modelData.icon || "")
                        color: tM.containsMouse ? root.pal.primary : root.pal.foreground
                        font.family: root.pal.fontFamily
                        font.pixelSize: root.expanded ? 19 : 16
                    }
                    Text {
                        visible: root.expanded || root.hostHeight >= 132
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: String(tile.modelData.label || "")
                        color: root.pal.on_surface_variant
                        font.family: root.pal.fontFamily
                        font.pixelSize: (root.widgetApi ? root.widgetApi.sf(9) : 9)
                    }
                }

                MouseArea {
                    id: tM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.triggerApp(tile.modelData)
                }
            }
        }
    }
}
