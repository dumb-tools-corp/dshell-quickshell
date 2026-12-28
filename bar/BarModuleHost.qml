import QtQuick
import ".."
import "../modules"

// Horizontal minimal bar zone renderer: clean edge-to-edge layout, no background pills
// on elements, Roman numeral workspaces, and user-configurable left/center/right zones.
Item {
    id: host

    required property var parentBarWindow
    anchors.fill: parent

    readonly property var barCfg: Config.bar || ({ left: [], center: [], right: [] })
    property int _sepTick: 0

    function isSeparatorVisible(zoneRow, idx, _tick) {
        if (!zoneRow || idx <= 0) return false;
        const kids = zoneRow.children;
        // Collect Repeater-generated slotWrap items (exclude the Repeater itself)
        const slots = [];
        for (let i = 0; i < kids.length; i++) {
            const c = kids[i];
            if (c && c.hasOwnProperty("slotActive")) slots.push(c);
        }
        if (idx <= 0 || idx >= slots.length - 1) return false;
        const prev = slots[idx - 1];
        const next = slots[idx + 1];
        if (!prev || !next) return false;
        if (prev.modelData === "sep" || next.modelData === "sep") return false;
        return !!prev.slotActive && !!next.slotActive;
    }

    function moduleComponent(id) {
        if (id === "ws") return compWs;
        if (id === "layout") return compLayout;
        if (id === "mpris") return compMpris;
        if (id === "activity") return compActivity;
        if (id === "clock") return compClock;
        if (id === "tray") return compTray;
        if (id === "tray_collapsible") return compTrayCollapsible;
        if (id === "bt") return compBt;
        if (id === "caffeine") return compCaffeine;
        if (id === "dictation") return compDictation;
        if (id === "net") return compNet;
        if (id === "vol") return compVol;
        if (id === "bell") return compBell;
        if (id === "kbd") return compKbd;
        if (id === "drives") return compDrives;
        if (id === "updates") return compUpdates;
        if (id === "bat") return compBat;
        if (id === "appearance") return compAppearance;
        if (id === "settings") return compSettings;
        if (id === "privacy") return compPrivacy;
        if (id === "appmenu") return compAppMenu;
        if (id === "osk") return compOsk;
        if (id === "sep") return compSep;
        return null;
    }

    Component { id: compWs; Workspaces { parentBar: host.parentBarWindow; visible: true; fgColor: host.parentBarWindow.modFg("ws"); mutedColor: host.parentBarWindow.modWsMuted("ws"); hoverColor: host.parentBarWindow.modHover("ws") } }
    Component { id: compLayout; LayoutModule { parentBar: host.parentBarWindow; fgColor: host.parentBarWindow.modFg("layout"); mutedColor: host.parentBarWindow.modWsMuted("layout"); hoverColor: host.parentBarWindow.modHover("layout") } }
    Component { id: compMpris; MprisModule { parentBar: host.parentBarWindow; fgColor: host.parentBarWindow.modFg("mpris"); mutedColor: host.parentBarWindow.modMuted("mpris"); hoverColor: host.parentBarWindow.modHover("mpris") } }
    Component { id: compActivity; ActivityPillModule { parentBar: host.parentBarWindow; fgColor: host.parentBarWindow.modFg("activity"); hoverColor: host.parentBarWindow.modHover("activity") } }
    Component { id: compClock; ClockModule { parentBar: host.parentBarWindow; visible: true; fgColor: host.parentBarWindow.modFg("clock"); hoverColor: host.parentBarWindow.modHover("clock"); onWidthChanged: if (host.parentBarWindow.wallpaperSamplingActive) host.parentBarWindow.scheduleContrastSample(false) } }
    Component { id: compTray; SystemTrayModule { parentBar: host.parentBarWindow; collapsible: false; fgColor: host.parentBarWindow.modFg("tray"); hoverColor: host.parentBarWindow.modHover("tray") } }
    Component { id: compTrayCollapsible; SystemTrayModule { parentBar: host.parentBarWindow; collapsible: true; fgColor: host.parentBarWindow.modFg("tray_collapsible"); hoverColor: host.parentBarWindow.modHover("tray_collapsible") } }
    Component { id: compBt; BluetoothModule { parentBar: host.parentBarWindow; visible: true; fgColor: host.parentBarWindow.modFg("bt"); mutedColor: host.parentBarWindow.modMuted("bt"); hoverColor: host.parentBarWindow.modHover("bt") } }
    Component { id: compCaffeine; CaffeineModule { parentBar: host.parentBarWindow; visible: true; fgColor: host.parentBarWindow.modFg("caffeine"); mutedColor: host.parentBarWindow.modMuted("caffeine"); hoverColor: host.parentBarWindow.modHover("caffeine") } }
    Component { id: compDictation; DictationModule { parentBar: host.parentBarWindow; visible: true; fgColor: host.parentBarWindow.modFg("dictation"); mutedColor: host.parentBarWindow.modMuted("dictation"); hoverColor: host.parentBarWindow.modHover("dictation") } }
    Component { id: compNet; NetworkModule { parentBar: host.parentBarWindow; visible: true; fgColor: host.parentBarWindow.modFg("net"); mutedColor: host.parentBarWindow.modMuted("net"); hoverColor: host.parentBarWindow.modHover("net") } }
    Component { id: compVol; VolumeModule { parentBar: host.parentBarWindow; fgColor: host.parentBarWindow.modFg("vol"); mutedColor: host.parentBarWindow.modMuted("vol"); hoverColor: host.parentBarWindow.modHover("vol") } }
    Component { id: compBell; NotificationBellModule { parentBar: host.parentBarWindow; notifications: host.parentBarWindow.notifications; visible: true; fgColor: host.parentBarWindow.modFg("bell"); mutedColor: host.parentBarWindow.modMuted("bell"); hoverColor: host.parentBarWindow.modHover("bell") } }
    Component { id: compKbd; KeyboardLayoutModule { parentBar: host.parentBarWindow; visible: true; fgColor: host.parentBarWindow.modFg("kbd"); hoverColor: host.parentBarWindow.modHover("kbd") } }
    Component { id: compDrives; DrivesModule { parentBar: host.parentBarWindow; fgColor: host.parentBarWindow.modFg("drives"); hoverColor: host.parentBarWindow.modHover("drives") } }
    Component { id: compUpdates; UpdatesModule { parentBar: host.parentBarWindow; fgColor: host.parentBarWindow.modFg("updates"); hoverColor: host.parentBarWindow.modHover("updates") } }
    Component { id: compBat; BatteryModule { parentBar: host.parentBarWindow; visible: true; fgColor: host.parentBarWindow.modFg("bat"); hoverColor: host.parentBarWindow.modHover("bat") } }
    Component { id: compAppearance; AppearanceModule { parentBar: host.parentBarWindow; visible: true; fgColor: host.parentBarWindow.modFg("appearance"); hoverColor: host.parentBarWindow.modHover("appearance") } }
    Component { id: compSettings; SettingsModule { parentBar: host.parentBarWindow; visible: true; fgColor: host.parentBarWindow.modFg("settings"); hoverColor: host.parentBarWindow.modHover("settings") } }
    Component { id: compPrivacy; PrivacyModule { parentBar: host.parentBarWindow; fgColor: host.parentBarWindow.modFg("privacy"); hoverColor: host.parentBarWindow.modHover("privacy") } }
    Component { id: compAppMenu; AppMenuModule { parentBar: host.parentBarWindow; fgColor: host.parentBarWindow.modFg("appmenu"); hoverColor: host.parentBarWindow.modHover("appmenu") } }
    Component { id: compOsk; OskModule { parentBar: host.parentBarWindow; fgColor: host.parentBarWindow.modFg("osk"); hoverColor: host.parentBarWindow.modHover("osk") } }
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
            readonly property bool slotActive: modelData !== "sep"
                && !!modLoader.item
                && modLoader.item.visible
                && modLoader.item.width > 0
            onSlotActiveChanged: host._sepTick++
            visible: modelData !== "sep"
                ? true
                : host.isSeparatorVisible(parent, index, host._sepTick)
            height: Theme.barHeight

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
                    host._sepTick++;
                }
                Component.onDestruction: {
                    if (_registeredItem && _registeredKey) {
                        host.parentBarWindow.unregisterModule(_registeredKey, _registeredItem);
                        _registeredItem = null;
                        _registeredKey = "";
                    }
                    host._sepTick++;
                }
            }
        }
    }

    // ---- LEFT ZONE ----
    Item {
        id: leftZoneClip
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: centerZone.width > 0
            ? Math.max(0, Math.floor(centerZone.x - 8))
            : Math.max(0, Math.floor(host.width - rightZone.width - 14))
        clip: true
        onWidthChanged: if (host.parentBarWindow.pointerInsideBar) host.parentBarWindow.updateHoveredItem()

        Row {
            id: leftZone
            objectName: "left"
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            height: Theme.barHeight
            onWidthChanged: {
                if (host.parentBarWindow.wallpaperSamplingActive) host.parentBarWindow.scheduleContrastSample(false);
                if (host.parentBarWindow.pointerInsideBar) host.parentBarWindow.updateHoveredItem();
            }
            onXChanged: if (host.parentBarWindow.pointerInsideBar) host.parentBarWindow.updateHoveredItem()

            Repeater {
                model: Array.isArray(host.barCfg.left) ? host.barCfg.left : []
                delegate: zoneSlotDelegate
            }
        }
    }

    // ---- CENTER ZONE ----
    Row {
        id: centerZone
        objectName: "center"
        anchors.centerIn: parent
        height: Theme.barHeight
        onWidthChanged: {
            if (host.parentBarWindow.wallpaperSamplingActive) host.parentBarWindow.scheduleContrastSample(false);
            if (host.parentBarWindow.pointerInsideBar) host.parentBarWindow.updateHoveredItem();
        }
        onXChanged: if (host.parentBarWindow.pointerInsideBar) host.parentBarWindow.updateHoveredItem()

        Repeater {
            model: Array.isArray(host.barCfg.center) ? host.barCfg.center : []
            delegate: zoneSlotDelegate
        }
    }

    // ---- RIGHT ZONE ----
    Item {
        id: rightZoneClip
        anchors.right: parent.right
        anchors.rightMargin: 2
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: centerZone.width > 0
            ? Math.max(0, Math.floor(host.width - 2 - (centerZone.x + centerZone.width) - 8))
            : Math.max(0, Math.floor(host.width - 8))
        clip: true
        onWidthChanged: if (host.parentBarWindow.pointerInsideBar) host.parentBarWindow.updateHoveredItem()

        Row {
            id: rightZone
            objectName: "right"
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: Theme.barHeight
            onWidthChanged: {
                if (host.parentBarWindow.wallpaperSamplingActive) host.parentBarWindow.scheduleContrastSample(false);
                if (host.parentBarWindow.pointerInsideBar) host.parentBarWindow.updateHoveredItem();
            }
            onXChanged: if (host.parentBarWindow.pointerInsideBar) host.parentBarWindow.updateHoveredItem()

            Repeater {
                model: Array.isArray(host.barCfg.right) ? host.barCfg.right : []
                delegate: zoneSlotDelegate
            }
        }
    }
}
