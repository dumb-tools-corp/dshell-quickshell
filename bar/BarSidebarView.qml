import QtQuick
import Quickshell
import Quickshell.Hyprland
import ".."
import "../modules"

// Natural vertical Sidebar renderer: renders the user's exact Config.bar zones
// (left -> top, center -> middle, right -> bottom) with Roman numeral workspaces,
// no launcher icon, no element background boxes, and full popup anchor registration.
Item {
    id: sb

    required property var parentBarWindow
    anchors.fill: parent

    readonly property var barCfg: Config.bar || ({ left: [], center: [], right: [] })

    SystemClock {
        id: sbClock
        precision: SystemClock.Minutes
    }

    function sidebarComponent(id) {
        if (id === "ws") return sbWsComp;
        if (id === "clock") return sbClockComp;
        if (id === "net") return sbNetComp;
        if (id === "bt") return sbBtComp;
        if (id === "vol") return sbVolComp;
        if (id === "bat") return sbBatComp;
        if (id === "bell") return sbBellComp;
        if (id === "caffeine") return sbCafComp;
        if (id === "layout") return sbLayoutComp;
        if (id === "mpris") return sbMprisComp;
        if (id === "activity") return sbActComp;
        if (id === "appearance") return sbAppComp;
        if (id === "settings") return sbSetComp;
        if (id === "tray") return sbTrayComp;
        if (id === "sep") return sbSepComp;
        return null;
    }

    // ---- Shared frameless sidebar icon button (no background box at rest, M3 icon) ----
    component SbBtn: Rectangle {
        id: btn
        property string iconName: ""
        property string subText: ""
        property color iconColor: sb.parentBarWindow.modFg("")
        property bool active: false
        property string tip: ""
        property bool showBadge: false
        property int acceptedBtns: Qt.LeftButton
        signal clicked(var mouse)
        signal wheeled(var wheel)

        width: Theme.sidebarWidth - 6
        height: subText.length > 0 ? Theme.sf(36) : Theme.sf(30)
        anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
        radius: Theme.moduleRadius
        color: (btnMa.containsMouse || btn.active) ? sb.parentBarWindow.modHover("") : "transparent"
        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

        Column {
            anchors.centerIn: parent
            spacing: 0
            M3Icon {
                anchors.horizontalCenter: parent.horizontalCenter
                icon: btn.iconName
                size: btn.subText.length > 0 ? Theme.fontSizeSmall : Theme.fontSize
                color: btn.active ? Theme.primary : btn.iconColor
            }
            Text {
                visible: btn.subText.length > 0
                anchors.horizontalCenter: parent.horizontalCenter
                text: btn.subText
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(9)
                font.bold: true
                color: Theme.on_surface_variant
            }
        }

        Rectangle {
            visible: btn.showBadge
            width: 5; height: 5; radius: 3
            anchors.top: parent.top; anchors.right: parent.right; anchors.margins: 4
            color: Theme.primary
        }

        MouseArea {
            id: btnMa
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: btn.acceptedBtns
            cursorShape: Qt.PointingHandCursor
            onEntered: if (btn.tip.length > 0 && sb.parentBarWindow.showTooltip) sb.parentBarWindow.showTooltip(btn, btn.tip)
            onExited: if (sb.parentBarWindow.hideTooltip) sb.parentBarWindow.hideTooltip(btn)
            onClicked: (m) => btn.clicked(m)
            onWheel: (w) => btn.wheeled(w)
        }
    }

    Component {
        id: sbWsComp
        Workspaces {
            parentBar: sb.parentBarWindow
            vertical: true
            fgColor: sb.parentBarWindow.modFg("ws")
            mutedColor: sb.parentBarWindow.modWsMuted("ws")
            hoverColor: sb.parentBarWindow.modHover("ws")
        }
    }

    Component {
        id: sbClockComp
        Rectangle {
            id: clkBtn
            width: Theme.sidebarWidth - 6
            height: clkCol.implicitHeight + 10
            radius: Theme.moduleRadius
            color: (clkMa.containsMouse || sb.parentBarWindow.activePopup === "calendar") ? sb.parentBarWindow.modHover("clock") : "transparent"
            Column {
                id: clkCol
                anchors.centerIn: parent
                spacing: 0
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatDateTime(sbClock.date, "HH"); font.family: Theme.fontFamily; font.pixelSize: Theme.sf(13); font.bold: true; color: sb.parentBarWindow.modFg("clock") }
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatDateTime(sbClock.date, "mm"); font.family: Theme.fontFamily; font.pixelSize: Theme.sf(13); font.bold: true; color: Theme.primary }
            }
            MouseArea {
                id: clkMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: sb.parentBarWindow.activePopup = (sb.parentBarWindow.activePopup === "calendar" ? "" : "calendar")
            }
        }
    }

    Component { id: sbNetComp; SbBtn { iconName: WifiState.networkIcon; iconColor: WifiState.hasInternet ? sb.parentBarWindow.modFg("net") : Theme.outline; active: sb.parentBarWindow.activePopup === "wifi"; tip: WifiState.ssid || "Network"; onClicked: sb.parentBarWindow.activePopup = (sb.parentBarWindow.activePopup === "wifi" ? "" : "wifi") } }
    Component { id: sbBtComp; SbBtn { iconName: BluetoothPower.enabled ? "bluetooth" : "bluetooth_disabled"; iconColor: BluetoothPower.enabled ? sb.parentBarWindow.modFg("bt") : Theme.outline; active: sb.parentBarWindow.activePopup === "bluetooth"; tip: "Bluetooth · " + BluetoothPower.subtitle; acceptedBtns: Qt.LeftButton | Qt.RightButton; onClicked: (m) => { if (m.button === Qt.RightButton) BluetoothPower.toggle(); else sb.parentBarWindow.activePopup = (sb.parentBarWindow.activePopup === "bluetooth" ? "" : "bluetooth"); } } }
    Component { id: sbVolComp; SbBtn { iconName: Audio.volumeIcon; iconColor: Audio.sinkMuted ? Theme.outline : sb.parentBarWindow.modFg("vol"); active: sb.parentBarWindow.activePopup === "volume"; tip: "Volume · " + Math.round(Audio.sinkVolume * 100) + "%"; acceptedBtns: Qt.LeftButton | Qt.RightButton; onClicked: (m) => { if (m.button === Qt.RightButton) Audio.toggleNodeMute(Audio.sink); else sb.parentBarWindow.activePopup = (sb.parentBarWindow.activePopup === "volume" ? "" : "volume"); }; onWheeled: (w) => Audio.stepSinkVolume(w.angleDelta.y > 0 ? 0.05 : -0.05) } }
    Component { id: sbBatComp; SbBtn { iconName: Battery.popupIcon; subText: Battery.percentage + "%"; iconColor: Battery.barColor; active: sb.parentBarWindow.activePopup === "battery"; tip: "Battery · " + Battery.percentage + "%"; onClicked: sb.parentBarWindow.activePopup = (sb.parentBarWindow.activePopup === "battery" ? "" : "battery") } }
    Component { id: sbBellComp; SbBtn { iconName: (sb.parentBarWindow.notifications && sb.parentBarWindow.notifications.dnd) ? "notifications_off" : "notifications"; showBadge: !!(sb.parentBarWindow.notifications && sb.parentBarWindow.notifications.unreadCount > 0); tip: "Notifications"; onClicked: if (sb.parentBarWindow.notifications) sb.parentBarWindow.notifications.toggleCenter() } }
    Component { id: sbCafComp; SbBtn { iconName: Caffeine.active ? "coffee" : "local_cafe"; iconColor: Caffeine.active ? Theme.primary : Theme.outline; tip: Caffeine.active ? "Caffeine On" : "Caffeine Off"; onClicked: Caffeine.toggle() } }
    Component { id: sbLayoutComp; SbBtn { iconName: ShellState.activeLayout === "scrolling" ? "view_carousel" : (ShellState.activeLayout === "lua:floating" ? "window" : "dashboard"); tip: "Layout: " + ShellState.activeLayout; onClicked: Hyprland.dispatch("hl.dsp.exec_cmd('quickshell ipc call osd layout ' .. (hl.get_active_workspace().tiled_layout or 'dwindle'))") } }
    Component { id: sbMprisComp; SbBtn { visible: !!(Media.activePlayer && String(Media.activePlayer.trackTitle || "").length > 0); iconName: (Media.activePlayer && Media.activePlayer.isPlaying) ? "pause" : "play_arrow"; iconColor: Theme.primary; tip: Media.activePlayer ? String(Media.activePlayer.trackTitle || "Media") : "Media"; onClicked: if (Media.activePlayer && Media.activePlayer.canTogglePlaying) Media.activePlayer.togglePlaying() } }
    Component { id: sbActComp; SbBtn { visible: FocusModes.activeMode.length > 0 || ShellState.capsLockOn; iconName: ShellState.capsLockOn ? "keyboard_capslock" : "spa"; iconColor: Theme.warning; tip: ShellState.capsLockOn ? "Caps Lock On" : ("Focus: " + FocusModes.activeMode); onClicked: sb.parentBarWindow.activePopup = (sb.parentBarWindow.activePopup === "settings" ? "" : "settings") } }
    Component { id: sbAppComp; SbBtn { iconName: "palette"; active: sb.parentBarWindow.activePopup === "appearance"; tip: "Appearance"; acceptedBtns: Qt.LeftButton | Qt.RightButton; onClicked: (m) => { if (m.button === Qt.RightButton) Theme.toggleMode(); else sb.parentBarWindow.activePopup = (sb.parentBarWindow.activePopup === "appearance" ? "" : "appearance"); } } }
    Component { id: sbSetComp; SbBtn { iconName: "settings"; active: sb.parentBarWindow.activePopup === "settings"; tip: "Control Center · Right-click: Settings Center"; acceptedBtns: Qt.LeftButton | Qt.RightButton; onClicked: (m) => { if (m.button === Qt.RightButton) Quickshell.execDetached(["quickshell", "ipc", "call", "settings", "toggle"]); else sb.parentBarWindow.activePopup = (sb.parentBarWindow.activePopup === "settings" ? "" : "settings"); } } }
    Component { id: sbTrayComp; SbBtn { iconName: "dock_to_bottom"; tip: "System Tray"; onClicked: sb.parentBarWindow.activePopup = (sb.parentBarWindow.activePopup === "settings" ? "" : "settings") } }
    Component { id: sbSepComp; Item { width: Theme.sidebarWidth - 14; height: 9; Rectangle { anchors.centerIn: parent; width: parent.width; height: 1; color: sb.parentBarWindow.modDividerColor("sep") } } }

    Component {
        id: sbSlotDelegate
        Loader {
            id: sbLoader
            required property string modelData
            required property int index
            anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
            property var _regItem: null
            property string _regKey: ""
            sourceComponent: sb.sidebarComponent(modelData)
            onLoaded: {
                if (item && modelData !== "sep") {
                    _regItem = item;
                    _regKey = modelData;
                    sb.parentBarWindow.registerModule(modelData, item);
                }
            }
            Component.onDestruction: {
                if (_regItem && _regKey) {
                    sb.parentBarWindow.unregisterModule(_regKey, _regItem);
                    _regItem = null;
                    _regKey = "";
                }
            }
        }
    }

    // Top zone (= Config.bar.left)
    Column {
        anchors.top: parent.top
        anchors.topMargin: 6
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 2
        Repeater { model: Array.isArray(sb.barCfg.left) ? sb.barCfg.left : []; delegate: sbSlotDelegate }
    }

    // Middle zone (= Config.bar.center)
    Column {
        anchors.centerIn: parent
        spacing: 2
        Repeater { model: Array.isArray(sb.barCfg.center) ? sb.barCfg.center : []; delegate: sbSlotDelegate }
    }

    // Bottom zone (= Config.bar.right)
    Column {
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 6
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 2
        Repeater { model: Array.isArray(sb.barCfg.right) ? sb.barCfg.right : []; delegate: sbSlotDelegate }
    }
}
