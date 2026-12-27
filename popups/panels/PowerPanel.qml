import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../.."
import ".."

// Shared Power actions subpanel inside SettingsPopup (slides in just like Wi-Fi / Bluetooth / Battery).
ColumnLayout {
    id: root

    property bool showBack: true
    property bool active: false
    signal backClicked()
    signal requestDismiss()

    property string confirmActionId: ""
    property string uptimeText: ""

    readonly property var actions: [
        { id: "lock",     key: "L", glyph: "󰌾", label: "Lock",      desc: "Lock session immediately", confirm: false, danger: false },
        { id: "sleep",    key: "S", glyph: "󰤄", label: "Sleep",     desc: "Suspend system to RAM",    confirm: false, danger: false },
        { id: "logout",   key: "E", glyph: "󰍃", label: "Log Out",   desc: "End Hyprland session",     confirm: true,  danger: false },
        { id: "reboot",   key: "R", glyph: "󰑐", label: "Restart",   desc: "Reboot the computer",      confirm: true,  danger: true  },
        { id: "poweroff", key: "P", glyph: "󰐥", label: "Shut Down", desc: "Power off completely",     confirm: true,  danger: true  }
    ]

    function parseUptime(raw) {
        const secs = Math.floor(parseFloat(String(raw || "").trim().split(/\s+/)[0]) || 0);
        if (secs <= 0) { root.uptimeText = ""; return; }
        const days = Math.floor(secs / 86400);
        const hrs = Math.floor((secs % 86400) / 3600);
        const mins = Math.floor((secs % 3600) / 60);
        if (days > 0) root.uptimeText = "Up " + days + "d " + hrs + "h";
        else if (hrs > 0) root.uptimeText = "Up " + hrs + "h " + mins + "m";
        else root.uptimeText = "Up " + Math.max(1, mins) + "m";
    }

    function executeAction(aid) {
        confirmResetTimer.stop();
        root.confirmActionId = "";
        root.requestDismiss();
        if (aid === "lock") {
            Quickshell.execDetached([
                "sh", "-c",
                "timeout 2 quickshell ipc call lockscreen lock >/dev/null 2>&1 || [ \"$(timeout 1 quickshell ipc call lockscreen isLocked 2>/dev/null)\" = \"true\" ] || pidof hyprlock >/dev/null 2>&1 || exec hyprlock --immediate-render"
            ]);
        } else if (aid === "sleep") {
            Quickshell.execDetached([
                "sh", "-c",
                "(timeout 2 quickshell ipc call lockscreen lockImmediate >/dev/null 2>&1 || [ \"$(timeout 1 quickshell ipc call lockscreen isLocked 2>/dev/null)\" = \"true\" ] || pidof hyprlock >/dev/null 2>&1 || (hyprlock --immediate-render >/dev/null 2>&1 &)); sleep 0.2; exec \"$1\" graceful-sleep --force",
                "_", Config.helperBin
            ]);
        } else if (aid === "logout") {
            Quickshell.execDetached([
                "sh", "-c",
                "if [ -n \"$XDG_SESSION_ID\" ]; then loginctl terminate-session \"$XDG_SESSION_ID\"; else hyprctl dispatch exit; fi"
            ]);
        } else if (aid === "reboot") {
            Quickshell.execDetached(["systemctl", "reboot"]);
        } else if (aid === "poweroff") {
            Quickshell.execDetached(["systemctl", "poweroff"]);
        }
    }

    function triggerAction(act) {
        if (!act) return;
        if (act.confirm && root.confirmActionId !== act.id) {
            root.confirmActionId = act.id;
            confirmResetTimer.restart();
            return;
        }
        executeAction(act.id);
    }

    function triggerById(aid) {
        for (let i = 0; i < actions.length; i++) {
            if (actions[i].id === aid) {
                triggerAction(actions[i]);
                return;
            }
        }
    }

    FileView {
        id: uptimeFile
        path: "/proc/uptime"
        watchChanges: false
        onLoaded: root.parseUptime(text())
    }

    Timer {
        id: confirmResetTimer
        interval: 4000
        repeat: false
        onTriggered: root.confirmActionId = ""
    }

    Shortcut { sequence: "L"; enabled: root.active; onActivated: root.triggerById("lock") }
    Shortcut { sequence: "S"; enabled: root.active; onActivated: root.triggerById("sleep") }
    Shortcut { sequence: "E"; enabled: root.active; onActivated: root.triggerById("logout") }
    Shortcut { sequence: "R"; enabled: root.active; onActivated: root.triggerById("reboot") }
    Shortcut { sequence: "P"; enabled: root.active; onActivated: root.triggerById("poweroff") }

    onActiveChanged: {
        if (active) {
            root.confirmActionId = "";
            uptimeFile.reload();
        } else {
            confirmResetTimer.stop();
            root.confirmActionId = "";
        }
    }

    Component.onCompleted: if (root.active) uptimeFile.reload()

    spacing: 12

    PanelHeader {
        showBack: root.showBack
        glyph: "󰐥"
        title: "Power"
        subtitle: root.uptimeText
        onBackClicked: root.backClicked()
    }

    Divider {}

    ColumnLayout {
        Layout.fillWidth: true
        spacing: Theme.listGap

        Repeater {
            model: root.actions
            delegate: Rectangle {
                id: actRow
                required property var modelData
                required property int index
                readonly property bool armed: root.confirmActionId === modelData.id
                readonly property int n: root.actions.length
                readonly property int topR: actM.pressed ? Theme.pressMorphRadius : ((armed || index === 0) ? Theme.listOuterRadius : Theme.listInnerRadius)
                readonly property int botR: actM.pressed ? Theme.pressMorphRadius : ((armed || index === n - 1) ? Theme.listOuterRadius : Theme.listInnerRadius)

                Layout.fillWidth: true
                implicitHeight: 48
                topLeftRadius: topR
                topRightRadius: topR
                bottomLeftRadius: botR
                bottomRightRadius: botR
                clip: true
                Accessible.role: Accessible.Button
                Accessible.name: actRow.armed ? ("Confirm " + actRow.modelData.label) : actRow.modelData.label
                color: armed ? (modelData.danger ? Theme.error : Theme.primary)
                     : Theme.surfaceContainerHigh
                border.width: 1
                border.color: armed
                    ? (modelData.danger ? Theme.error : Theme.primary)
                    : (actM.containsMouse ? (modelData.danger ? Theme.alpha(Theme.error, 0.7) : Theme.alpha(Theme.foreground, 0.30)) : Theme.outline_variant)

                Behavior on topLeftRadius { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionFastOvershoot } }
                Behavior on topRightRadius { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionFastOvershoot } }
                Behavior on bottomLeftRadius { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionFastOvershoot } }
                Behavior on bottomRightRadius { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionFastOvershoot } }
                Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

                Rectangle {
                    anchors.fill: parent
                    topLeftRadius: parent.topLeftRadius
                    topRightRadius: parent.topRightRadius
                    bottomLeftRadius: parent.bottomLeftRadius
                    bottomRightRadius: parent.bottomRightRadius
                    color: Theme.stateLayer(
                        actRow.armed ? Theme.on_primary : (actRow.modelData.danger ? Theme.error : Theme.foreground),
                        actM.containsMouse,
                        actM.pressed,
                        false
                    )
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 10

                    Text {
                        Layout.preferredWidth: 20
                        horizontalAlignment: Text.AlignHCenter
                        text: Theme.icon(actRow.modelData.glyph)
                        font.family: Theme.iconFontFor(actRow.modelData.glyph)
                        font.pixelSize: Theme.iconPx(actRow.modelData.glyph, Theme.sf(16))
                        color: actRow.armed
                             ? (actRow.modelData.danger ? Theme.on_error : Theme.on_primary)
                             : (actRow.modelData.danger && actM.containsMouse ? Theme.error : Theme.primary)
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1

                        Text {
                            Layout.fillWidth: true
                            text: actRow.armed ? ("Click again to " + actRow.modelData.label) : actRow.modelData.label
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.bold: true
                            color: actRow.armed
                                 ? (actRow.modelData.danger ? Theme.on_error : Theme.on_primary)
                                 : Theme.foreground
                        }

                        Text {
                            Layout.fillWidth: true
                            text: actRow.modelData.desc
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                            color: actRow.armed
                                 ? Theme.alpha(actRow.modelData.danger ? Theme.on_error : Theme.on_primary, 0.85)
                                 : Theme.on_surface_variant
                        }
                    }

                    Rectangle {
                        implicitWidth: 20
                        implicitHeight: 20
                        radius: Config.cornerRadius
                        color: actRow.armed
                             ? Theme.alpha(actRow.modelData.danger ? Theme.on_error : Theme.on_primary, 0.18)
                             : Theme.surface
                        border.width: 1
                        border.color: actRow.armed
                                    ? Theme.alpha(actRow.modelData.danger ? Theme.on_error : Theme.on_primary, 0.45)
                                    : Theme.outline_variant

                        Text {
                            anchors.centerIn: parent
                            text: actRow.modelData.key
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.max(8, Math.round(9 * Config.fontScale))
                            font.bold: true
                            color: actRow.armed
                                 ? (actRow.modelData.danger ? Theme.on_error : Theme.on_primary)
                                 : Theme.on_surface_variant
                        }
                    }
                }

                MouseArea {
                    id: actM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.triggerAction(actRow.modelData)
                }
            }
        }
    }
}
