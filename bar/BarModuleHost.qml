import QtQuick
import ".."
import "../modules"

// Horizontal bar zone renderer supporting both:
// - Minimal (Standard): original clean edge-to-edge layout, no background pills on elements, Roman numeral workspaces.
// - Classic (ChromeOS Material 3 Shelf): full-width shelf, left user modules, centered ChromeOS app icons,
//   and right unified ChromeOS status pill (date/time + right status icons).
Item {
    id: host

    required property var parentBarWindow
    anchors.fill: parent

    readonly property bool isClassic: parentBarWindow.isClassic
    readonly property var barCfg: Config.bar || ({ left: [], center: [], right: [] })
    readonly property bool clockInCenter: Array.isArray(barCfg.center) && barCfg.center.indexOf("clock") >= 0
    readonly property var classicCenterExtras: {
        const c = Array.isArray(barCfg.center) ? barCfg.center : [];
        return c.filter(x => x !== "clock");
    }
    readonly property var classicRightList: {
        const r = Array.isArray(barCfg.right) ? barCfg.right.slice() : [];
        if (clockInCenter && r.indexOf("clock") < 0) r.push("clock");
        return r;
    }

    function moduleComponent(id) {
        if (id === "ws") return compWs;
        if (id === "layout") return compLayout;
        if (id === "mpris") return compMpris;
        if (id === "activity") return compActivity;
        if (id === "clock") return compClock;
        if (id === "tray") return compTray;
        if (id === "bt") return compBt;
        if (id === "caffeine") return compCaffeine;
        if (id === "net") return compNet;
        if (id === "vol") return compVol;
        if (id === "bell") return compBell;
        if (id === "bat") return compBat;
        if (id === "appearance") return compAppearance;
        if (id === "settings") return compSettings;
        if (id === "sep") return compSep;
        return null;
    }

    Component { id: compWs; Workspaces { parentBar: host.parentBarWindow; visible: true; fgColor: host.parentBarWindow.modFg("ws"); mutedColor: host.parentBarWindow.modWsMuted("ws"); hoverColor: host.parentBarWindow.modHover("ws") } }
    Component { id: compLayout; LayoutModule { parentBar: host.parentBarWindow; fgColor: host.parentBarWindow.modFg("layout"); mutedColor: host.parentBarWindow.modWsMuted("layout"); hoverColor: host.parentBarWindow.modHover("layout") } }
    Component { id: compMpris; MprisModule { parentBar: host.parentBarWindow; fgColor: host.parentBarWindow.modFg("mpris"); mutedColor: host.parentBarWindow.modMuted("mpris"); hoverColor: host.parentBarWindow.modHover("mpris") } }
    Component { id: compActivity; ActivityPillModule { parentBar: host.parentBarWindow; fgColor: host.parentBarWindow.modFg("activity"); hoverColor: host.parentBarWindow.modHover("activity") } }
    Component { id: compClock; ClockModule { parentBar: host.parentBarWindow; visible: true; fgColor: host.parentBarWindow.modFg("clock"); hoverColor: host.parentBarWindow.modHover("clock"); onWidthChanged: if (host.parentBarWindow.wallpaperSamplingActive) host.parentBarWindow.scheduleContrastSample(false) } }
    Component { id: compTray; SystemTrayModule { parentBar: host.parentBarWindow; fgColor: host.parentBarWindow.modFg("tray"); hoverColor: host.parentBarWindow.modHover("tray") } }
    Component { id: compBt; BluetoothModule { parentBar: host.parentBarWindow; visible: true; fgColor: host.parentBarWindow.modFg("bt"); mutedColor: host.parentBarWindow.modMuted("bt"); hoverColor: host.parentBarWindow.modHover("bt") } }
    Component { id: compCaffeine; CaffeineModule { parentBar: host.parentBarWindow; visible: true; fgColor: host.parentBarWindow.modFg("caffeine"); mutedColor: host.parentBarWindow.modMuted("caffeine"); hoverColor: host.parentBarWindow.modHover("caffeine") } }
    Component { id: compNet; NetworkModule { parentBar: host.parentBarWindow; visible: true; fgColor: host.parentBarWindow.modFg("net"); mutedColor: host.parentBarWindow.modMuted("net"); hoverColor: host.parentBarWindow.modHover("net") } }
    Component { id: compVol; VolumeModule { parentBar: host.parentBarWindow; fgColor: host.parentBarWindow.modFg("vol"); mutedColor: host.parentBarWindow.modMuted("vol"); hoverColor: host.parentBarWindow.modHover("vol") } }
    Component { id: compBell; NotificationBellModule { parentBar: host.parentBarWindow; notifications: host.parentBarWindow.notifications; visible: true; fgColor: host.parentBarWindow.modFg("bell"); mutedColor: host.parentBarWindow.modMuted("bell"); hoverColor: host.parentBarWindow.modHover("bell") } }
    Component { id: compBat; BatteryModule { parentBar: host.parentBarWindow; visible: true; fgColor: host.parentBarWindow.modFg("bat"); hoverColor: host.parentBarWindow.modHover("bat") } }
    Component { id: compAppearance; AppearanceModule { parentBar: host.parentBarWindow; visible: true; fgColor: host.parentBarWindow.modFg("appearance"); hoverColor: host.parentBarWindow.modHover("appearance") } }
    Component { id: compSettings; SettingsModule { parentBar: host.parentBarWindow; visible: true; fgColor: host.parentBarWindow.modFg("settings"); hoverColor: host.parentBarWindow.modHover("settings") } }
    Component {
        id: compSep
        Item {
            property string contrastKey: "sep"
            width: 10
            height: Theme.barHeight
            Rectangle {
                anchors.centerIn: parent
                width: 1
                height: 14
                color: host.parentBarWindow.modDividerColor(parent.contrastKey)
                Behavior on color { ColorAnimation { duration: 200 } }
            }
        }
    }

    Component {
        id: zoneSlotDelegate
        Row {
            id: slotWrap
            required property string modelData
            required property int index
            readonly property string regId: modelData === "sep"
                ? ("sep_" + (parent && parent.objectName ? parent.objectName : "z") + "_" + index)
                : modelData
            readonly property bool modVisible: modLoader.item ? (modLoader.item.visible && modLoader.item.width > 0) : false
            readonly property bool showGap: index > 0 && modVisible && modelData === "activity"
            height: Theme.barHeight

            Item { visible: slotWrap.showGap; width: visible ? 6 : 0; height: Theme.barHeight }

            Loader {
                id: modLoader
                anchors.verticalCenter: parent.verticalCenter
                property var _registeredItem: null
                property string _registeredKey: ""
                sourceComponent: host.moduleComponent(slotWrap.modelData)
                onLoaded: {
                    if (slotWrap.modelData === "sep" && item && item.hasOwnProperty("contrastKey")) item.contrastKey = slotWrap.regId;
                    _registeredItem = item;
                    _registeredKey = slotWrap.regId;
                    host.parentBarWindow.registerModule(slotWrap.regId, item);
                }
                Component.onDestruction: {
                    if (_registeredItem && _registeredKey) {
                        host.parentBarWindow.unregisterModule(_registeredKey, _registeredItem);
                        _registeredItem = null;
                        _registeredKey = "";
                    }
                }
            }
        }
    }

    // ---- LEFT ZONE (Always transparent, no element boxes, Roman numeral workspaces) ----
    Item {
        id: leftZoneClip
        anchors.left: parent.left
        anchors.leftMargin: host.isClassic ? 8 : 0
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: centerWrap.width > 0
            ? Math.max(0, Math.floor(centerWrap.x - (host.isClassic ? 16 : 8)))
            : Math.max(0, Math.floor(host.width - rightStatusBox.width - 14))
        clip: true

        Row {
            id: leftZone
            objectName: "left"
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            height: Theme.barHeight
            onWidthChanged: if (host.parentBarWindow.wallpaperSamplingActive) host.parentBarWindow.scheduleContrastSample(false)

            Repeater {
                model: Array.isArray(host.barCfg.left) ? host.barCfg.left : []
                delegate: zoneSlotDelegate
            }
        }
    }

    // ---- CENTER ZONE (Minimal: configured center modules; Classic: ChromeOS centered app shelf + extra center modules) ----
    Row {
        id: centerWrap
        anchors.centerIn: parent
        height: Theme.barHeight
        spacing: 8

        BarChromeShelfApps {
            visible: host.isClassic
            parentBar: host.parentBarWindow
            anchors.verticalCenter: parent.verticalCenter
        }

        Row {
            id: centerZone
            objectName: "center"
            height: Theme.barHeight
            anchors.verticalCenter: parent.verticalCenter
            onWidthChanged: if (host.parentBarWindow.wallpaperSamplingActive) host.parentBarWindow.scheduleContrastSample(false)

            Repeater {
                model: host.isClassic
                    ? host.classicCenterExtras
                    : (Array.isArray(host.barCfg.center) ? host.barCfg.center : [])
                delegate: zoneSlotDelegate
            }
        }
    }

    // ---- RIGHT ZONE (Minimal: clean transparent row; Classic: ChromeOS M3 rounded status pill on the right) ----
    Item {
        id: rightZoneClip
        anchors.right: parent.right
        anchors.rightMargin: host.isClassic ? 8 : 2
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: centerWrap.width > 0
            ? Math.max(0, Math.floor(host.width - (host.isClassic ? 8 : 2) - (centerWrap.x + centerWrap.width) - 8))
            : Math.max(0, Math.floor(host.width - 8))
        clip: true

        Rectangle {
            id: rightStatusBox
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: host.isClassic ? Math.max(28, Theme.barHeight - 8) : Theme.barHeight
            width: rightZone.width > 0 ? Math.min(parent.width, rightZone.width + (host.isClassic ? 14 : 0)) : 0
            radius: host.isClassic ? (Theme.isBrutalist ? 0 : Math.round(height / 2)) : 0
            color: host.isClassic ? Theme.alpha(Theme.surfaceContainerHighest, 0.88) : "transparent"
            border.width: host.isClassic ? 1 : 0
            border.color: Theme.alpha(Theme.outline_variant, 0.75)

            Row {
                id: rightZone
                objectName: "right"
                anchors.right: parent.right
                anchors.rightMargin: host.isClassic ? 7 : 0
                anchors.verticalCenter: parent.verticalCenter
                height: Theme.barHeight
                onWidthChanged: if (host.parentBarWindow.wallpaperSamplingActive) host.parentBarWindow.scheduleContrastSample(false)

                Repeater {
                    model: host.isClassic
                        ? host.classicRightList
                        : (Array.isArray(host.barCfg.right) ? host.barCfg.right : [])
                    delegate: zoneSlotDelegate
                }
            }
        }
    }
}
