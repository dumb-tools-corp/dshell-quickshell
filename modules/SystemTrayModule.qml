import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import ".."

Row {
    id: root

    property var parentBar: null
    property bool collapsible: Config.trayCollapsible
    property bool expanded: false
    property color fgColor: Theme.foreground
    property color hoverColor: Theme.subtleBgHover

    readonly property int iconSize: 16
    readonly property int expanderWidth: 24
    readonly property bool entriesShown: !root.collapsible || root.expanded

    readonly property int visibleTrayCount: {
        const _hidden = Config.trayHiddenApps;
        const vals = (SystemTray.items && SystemTray.items.values) ? SystemTray.items.values : [];
        let c = 0;
        for (let i = 0; i < vals.length; i++) {
            const it = vals[i];
            if (!it) continue;
            const key = String(it.id || it.title || "").trim();
            if (!Config.isTrayAppHidden(key)) c++;
        }
        return c;
    }

    readonly property var orderedTrayItems: {
        const vals = (SystemTray.items && SystemTray.items.values) ? SystemTray.items.values : [];
        const active = [];
        const passive = [];
        for (let i = 0; i < vals.length; i++) {
            const it = vals[i];
            if (!it) continue;
            if (it.status === Status.Passive) passive.push(it);
            else active.push(it);
        }
        return active.concat(passive);
    }

    spacing: 0
    visible: visibleTrayCount > 0

    component TrayEntry: Rectangle {
        id: entry

        required property var modelData
        property var trayRoot: null
        readonly property var item: modelData

        readonly property string appKey: item ? String(item.id || item.title || "").trim() : ""
        Accessible.role: Accessible.Button
        Accessible.name: (item && (item.title || item.id)) ? String(item.title || item.id) : (appKey || "System tray item")
        readonly property bool hiddenByUser: {
            const _h = Config.trayHiddenApps;
            return Config.isTrayAppHidden(appKey);
        }

        readonly property bool barHoverTarget: true
        readonly property bool isHovered: (trayRoot && trayRoot.parentBar) ? (trayRoot.parentBar.hoveredItem === entry) : trayMouse.containsMouse
        readonly property bool isActive: !!trayRoot && !!trayRoot.parentBar && trayRoot.parentBar.activePopup === "traymenu" && trayRoot.parentBar.trayItem === entry.item

        visible: !hiddenByUser
        width: (trayRoot && trayRoot.entriesShown && !hiddenByUser) ? Theme.moduleWidth : 0
        height: Theme.barHeight
        clip: true
        color: (isHovered || isActive) ? (trayRoot ? trayRoot.hoverColor : Theme.subtleBgHover) : "transparent"
        radius: Theme.moduleRadius

        Behavior on width {
            NumberAnimation { duration: Theme.durationFaster; easing.type: Theme.easingDecelerate }
        }
        Behavior on color { ColorAnimation { duration: Theme.durationFaster } }

        function openMenu() {
            const bar = entry.trayRoot ? entry.trayRoot.parentBar : null;
            if (!bar || !entry.item) return;
            const same = bar.activePopup === "traymenu" && bar.trayItem === entry.item;
            bar.trayItem = entry.item;
            bar.trayAnchor = entry;
            bar.activePopup = same ? "" : "traymenu";
        }

        Text {
            anchors.centerIn: parent
            visible: trayIcon.status !== Image.Ready
            text: entry.item && entry.item.title ? entry.item.title.charAt(0).toUpperCase() : "?"
            font.family: Theme.monoFontFamily
            font.pixelSize: Theme.fontSize
            font.bold: true
            color: entry.trayRoot ? entry.trayRoot.fgColor : Theme.foreground
        }

        IconImage {
            id: trayIcon
            anchors.centerIn: parent
            width: entry.trayRoot ? entry.trayRoot.iconSize : 16
            height: entry.trayRoot ? entry.trayRoot.iconSize : 16
            implicitSize: entry.trayRoot ? entry.trayRoot.iconSize : 16
            mipmap: true
            source: entry.item ? entry.item.icon : ""
        }

        MouseArea {
            id: trayMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

            onClicked: (mouse) => {
                if (!entry.item) return;
                if (mouse.button === Qt.RightButton) {
                    entry.openMenu();
                } else if (mouse.button === Qt.MiddleButton) {
                    entry.item.secondaryActivate();
                } else if (entry.item.onlyMenu) {
                    entry.openMenu();
                } else {
                    entry.item.activate();
                }
            }
        }
    }

    // Optional collapsible tray toggle button (hidden when Config.trayCollapsible is false)
    Rectangle {
        id: expanderBtn
        visible: root.collapsible
        width: root.collapsible ? root.expanderWidth : 0
        height: Theme.barHeight
        radius: Theme.moduleRadius
        Accessible.role: Accessible.Button
        Accessible.name: root.expanded ? "Collapse system tray" : "Expand system tray"
        readonly property bool barHoverTarget: true
        readonly property bool isHovered: root.parentBar ? (root.parentBar.hoveredItem === expanderBtn) : expanderMouse.containsMouse
        color: isHovered ? root.hoverColor : "transparent"

        Text {
            anchors.centerIn: parent
            text: Theme.barIcon(root.expanded ? "chevron-up" : "chevron-down")
            font.family: Theme.barIconFont
            font.pixelSize: Theme.sf(14)
            color: root.fgColor
        }

        MouseArea {
            id: expanderMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.expanded = !root.expanded
        }
    }

    Repeater {
        id: trayRepeater
        model: root.orderedTrayItems
        delegate: TrayEntry {
            trayRoot: root
        }
    }
}
