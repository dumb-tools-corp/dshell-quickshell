import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import ".."
import "../services"

// Notification Center drawer UI, lazy-loaded on demand and unloaded after close animation.
Scope {
    id: root

    required property var daemon
    property var parentBar: null

    property bool _centerClosing: false

    Timer {
        id: centerUnloadTimer
        interval: 180
        repeat: false
        onTriggered: root._centerClosing = false
    }

    Connections {
        target: root.daemon
        function onCenterOpenChanged() {
            if (!root.daemon) return;
            if (root.daemon.centerOpen) {
                centerUnloadTimer.stop();
                root._centerClosing = false;
            } else {
                root._centerClosing = true;
                centerUnloadTimer.restart();
            }
        }
    }

    LazyLoader {
        activeAsync: !ShellState.screenLocked && !!root.daemon && (root.daemon.centerOpen || root._centerClosing)

        PanelWindow {
            id: centerWin
            property bool _animShown: false
            property bool _closing: false
            property int selectedIndex: -1
            property int ageTick: 0
            readonly property bool open: !!root.daemon && root.daemon.centerOpen
            readonly property bool isBottomBar: Config.barPosition === "bottom"

            readonly property var snoozedAppsList: {
                const _t = centerWin.ageTick;
                const _rev = root.daemon ? root.daemon.snoozeRev : 0;
                const map = Config.notificationSnoozedUntil;
                if (!map || typeof map !== "object") return [];
                const now = Date.now();
                const out = [];
                for (const app in map) {
                    const until = Number(map[app]) || 0;
                    if (until > now) {
                        const mins = Math.max(1, Math.ceil((until - now) / 60000));
                        out.push({ appName: app, label: mins >= 60 ? (Math.ceil(mins / 60) + "h") : (mins + "m") });
                    }
                }
                return out;
            }

            // Ordered list of currently visible notification HIDs across Flat or Grouped views.
            readonly property var visibleNavHids: {
                if (!root.daemon) return [];
                const _rev = root.daemon.historyRev;
                const _col = root.daemon.collapsedApps;
                const out = [];
                if (!root.daemon.groupByApp) {
                    for (let i = 0; i < root.daemon.history.count; i++) {
                        out.push(root.daemon.history.get(i).hid);
                    }
                    return out;
                }
                const groups = root.daemon.buildGroupedHistory();
                for (let g = 0; g < groups.length; g++) {
                    const grp = groups[g];
                    const collapsed = grp.items.length > 1 && !!(_col && _col[grp.appName]);
                    if (collapsed) continue;
                    for (let j = 0; j < grp.items.length; j++) {
                        out.push(grp.items[j].hid);
                    }
                }
                return out;
            }
            readonly property int selectedHid: (selectedIndex >= 0 && selectedIndex < visibleNavHids.length)
                ? visibleNavHids[selectedIndex]
                : -1

            Timer {
                interval: 60000
                running: centerWin.open && centerWin.visible
                repeat: true
                onTriggered: centerWin.ageTick++
            }

            function clampSelection() {
                const len = visibleNavHids.length;
                if (len === 0) selectedIndex = -1;
                else if (selectedIndex >= len) selectedIndex = len - 1;
                else if (selectedIndex < 0 && len > 0) selectedIndex = 0;
            }

            function focusSelected() {
                if (!root.daemon || centerWin.selectedHid < 0) return;
                for (let i = 0; i < root.daemon.history.count; i++) {
                    const it = root.daemon.history.get(i);
                    if (it.hid === centerWin.selectedHid) {
                        root.daemon.focusAppWindow(it.desktopEntry, it.appName);
                        root.daemon.closeCenter();
                        return;
                    }
                }
            }

            onVisibleNavHidsChanged: clampSelection()

            readonly property int maxCenterHeight: Math.min(620, screen ? Math.max(240, screen.height - Theme.barHeight - 40) : 620)
            readonly property int maxListHeight: Math.max(120, maxCenterHeight - 140)
            readonly property var grabWindows: {
                const wins = [centerWin];
                if (root.parentBar) {
                    wins.push(root.parentBar);
                } else if (root.daemon && root.daemon["barWindows"] && root.daemon["barWindows"].length > 0) {
                    const list = root.daemon["barWindows"];
                    for (let i = 0; i < list.length; i++) {
                        if (list[i]) wins.push(list[i]);
                    }
                }
                return wins;
            }

            visible: open || _closing
            screen: root.daemon ? root.daemon.targetScreen : null
            anchors.top: !isBottomBar
            anchors.bottom: isBottomBar
            anchors.right: true
            margins.top: isBottomBar ? 0 : (Theme.barHeight + Theme.barMargin + Theme.popupGapTop)
            margins.bottom: isBottomBar ? (Theme.barHeight + Theme.barMargin + Theme.popupGapBottom) : 0
            margins.right: Theme.popupGapRight
            implicitWidth: Math.min(364, screen ? Math.max(280, screen.width - Theme.popupGapLeft - Theme.popupGapRight) : 364)
            implicitHeight: Math.min(maxCenterHeight, Math.max(220, centerCol.implicitHeight + 28))
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-notif-center"
            WlrLayershell.keyboardFocus: (open && visible) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            Timer {
                id: centerCloseTimer
                interval: 145
                repeat: false
                onTriggered: centerWin._closing = false
            }

            Component.onCompleted: {
                if (open && root.daemon) {
                    centerWin.selectedIndex = root.daemon.history.count > 0 ? 0 : -1;
                    Qt.callLater(() => {
                        if (centerWin.open) {
                            centerWin._animShown = true;
                            centerKeyScope.forceActiveFocus();
                        }
                    });
                }
            }

            onOpenChanged: {
                if (open) {
                    centerCloseTimer.stop();
                    _closing = false;
                    centerWin.selectedIndex = (root.daemon && root.daemon.history.count > 0) ? 0 : -1;
                    Qt.callLater(() => {
                        if (centerWin.open) {
                            centerWin._animShown = true;
                            centerKeyScope.forceActiveFocus();
                        }
                    });
                } else {
                    _animShown = false;
                    _closing = true;
                    centerCloseTimer.restart();
                }
            }

            Connections {
                target: root.daemon ? root.daemon.history : null
                function onCountChanged() { centerWin.clampSelection(); }
            }

            Item {
                id: centerKeyScope
                focus: true
                Keys.onPressed: (ev) => {
                    if (!root.daemon) return;
                    const navLen = centerWin.visibleNavHids.length;
                    if (ev.key === Qt.Key_Down || ev.key === Qt.Key_J) {
                        if (navLen > 0) {
                            centerWin.selectedIndex = (centerWin.selectedIndex + 1) % navLen;
                            if (!root.daemon.groupByApp) historyList.positionViewAtIndex(centerWin.selectedIndex, ListView.Contain);
                        }
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Up || ev.key === Qt.Key_K) {
                        if (navLen > 0) {
                            centerWin.selectedIndex = centerWin.selectedIndex <= 0 ? (navLen - 1) : (centerWin.selectedIndex - 1);
                            if (!root.daemon.groupByApp) historyList.positionViewAtIndex(centerWin.selectedIndex, ListView.Contain);
                        }
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) {
                        centerWin.focusSelected();
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Delete || ev.key === Qt.Key_Backspace
                               || (ev.key === Qt.Key_D && !(ev.modifiers & Qt.ShiftModifier))) {
                        if (centerWin.selectedHid >= 0) {
                            root.daemon.removeHistory(centerWin.selectedHid);
                            centerWin.clampSelection();
                        }
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_M || (ev.key === Qt.Key_D && (ev.modifiers & Qt.ShiftModifier))) {
                        root.daemon.dnd = !root.daemon.dnd;
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_C && (ev.modifiers & Qt.ShiftModifier)) {
                        root.daemon.clearHistory();
                        ev.accepted = true;
                    }
                }
            }

            Shortcut {
                sequence: "Escape"
                enabled: centerWin.open && centerWin.visible
                onActivated: if (root.daemon) root.daemon.closeCenter()
            }

            NumberAnimation {
                id: groupedScrollAnim
                target: groupedFlick
                property: "contentY"
                duration: 140
                easing.type: Easing.OutCubic
            }

            function scrollGroupedToItem(cardItem) {
                if (!cardItem || !groupedFlick.visible) return;
                const pt = cardItem.mapToItem(groupedCol, 0, 0);
                const top = pt.y;
                const bottom = top + cardItem.height;
                const pad = 6;
                const maxY = Math.max(0, groupedFlick.contentHeight - groupedFlick.height);
                let targetY = groupedFlick.contentY;
                if (top - pad < groupedFlick.contentY) {
                    targetY = Math.max(0, top - pad);
                } else if (bottom + pad > groupedFlick.contentY + groupedFlick.height) {
                    targetY = Math.min(maxY, bottom + pad - groupedFlick.height);
                } else {
                    return;
                }
                groupedScrollAnim.stop();
                groupedScrollAnim.to = targetY;
                groupedScrollAnim.start();
            }

            HyprlandFocusGrab {
                windows: centerWin.grabWindows
                active: centerWin.open && centerWin.visible
                onCleared: if (root.daemon) root.daemon.closeCenter()
            }

            Rectangle {
                id: centerFrame
                width: parent.width
                height: parent.height
                y: 0
                opacity: centerWin._animShown ? 1.0 : 0.0
                scale: centerWin._animShown ? 1.0 : 0.975
                transformOrigin: centerWin.isBottomBar ? Item.BottomRight : Item.TopRight
                Behavior on y { NumberAnimation { duration: centerWin._animShown ? 175 : 130; easing.type: centerWin._animShown ? Easing.OutCubic : Easing.InCubic } }
                Behavior on opacity { NumberAnimation { duration: centerWin._animShown ? 160 : 120; easing.type: centerWin._animShown ? Easing.OutCubic : Easing.InCubic } }
                Behavior on scale { NumberAnimation { duration: centerWin._animShown ? 175 : 130; easing.type: centerWin._animShown ? Easing.OutCubic : Easing.InCubic } }
                color: Theme.surface
                border.width: Theme.popupBorderWidth
                border.color: Theme.popupBorderColor
                radius: Theme.popupRadius

                Column {
                    id: centerCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 14
                    spacing: 10

                    // Header
                    Item {
                        width: parent.width
                        height: 28

                        Row {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.daemon.dnd ? "󰂛" : "󰂚"
                                font.family: Theme.fontFamily; font.pixelSize: Theme.sf(16)
                                color: root.daemon.dnd ? Theme.warning : Theme.primary
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Notifications"
                                font.family: Theme.fontFamily; font.pixelSize: Theme.fontSize; font.bold: true
                                color: Theme.foreground
                            }
                            Text {
                                visible: root.daemon.history.count > 0
                                anchors.verticalCenter: parent.verticalCenter
                                text: "(" + root.daemon.history.count + ")"
                                font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                                color: Theme.on_surface_variant
                            }
                        }

                        Row {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8

                            Rectangle {
                                visible: root.daemon.history.count > 1
                                width: grpLbl.implicitWidth + 12
                                height: 24; radius: Config.cornerRadius
                                color: root.daemon.groupByApp ? Theme.alpha(Theme.primary, 0.18) : Theme.surface_variant
                                border.width: 1; border.color: root.daemon.groupByApp ? Theme.primary : Theme.outline_variant
                                Text {
                                    id: grpLbl; anchors.centerIn: parent
                                    text: root.daemon.groupByApp ? "Grouped" : "Flat"
                                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10); font.bold: root.daemon.groupByApp
                                    color: root.daemon.groupByApp ? Theme.primary : Theme.on_surface_variant
                                }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: root.daemon.groupByApp = !root.daemon.groupByApp
                                }
                            }

                            Rectangle {
                                width: dndLbl.implicitWidth + 14
                                height: 24; radius: Config.cornerRadius
                                color: root.daemon.dnd ? Theme.alpha(Theme.warning, 0.2) : Theme.surface_variant
                                border.width: 1; border.color: root.daemon.dnd ? Theme.warning : Theme.outline_variant
                                Text {
                                    id: dndLbl; anchors.centerIn: parent
                                    text: root.daemon.dnd ? "DND On" : "DND Off"
                                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10); font.bold: root.daemon.dnd
                                    color: root.daemon.dnd ? Theme.warning : Theme.on_surface_variant
                                }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: root.daemon.dnd = !root.daemon.dnd
                                }
                            }

                            Rectangle {
                                visible: root.daemon.history.count > 0
                                width: clrLbl.implicitWidth + 14
                                height: 24; radius: Config.cornerRadius
                                color: clrM.containsMouse ? Theme.alpha(Theme.error, 0.2) : "transparent"
                                border.width: 1; border.color: Theme.outline_variant
                                Text {
                                    id: clrLbl; anchors.centerIn: parent
                                    text: "Clear"
                                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10)
                                    color: clrM.containsMouse ? Theme.error : Theme.on_surface_variant
                                }
                                MouseArea {
                                    id: clrM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: root.daemon.clearHistory()
                                }
                            }
                        }
                    }

                    Rectangle { width: parent.width; height: 1; color: Theme.outline_variant }

                    // Muted Apps strip (shown when any app is muted, 1-click unmute)
                    Flow {
                        visible: Array.isArray(Config.mutedNotificationApps) && Config.mutedNotificationApps.length > 0
                        width: parent.width
                        spacing: 5

                        Text {
                            height: 22
                            verticalAlignment: Text.AlignVCenter
                            text: "Muted:"
                            font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9); font.bold: true
                            color: Theme.warning
                        }

                        Repeater {
                            model: Array.isArray(Config.mutedNotificationApps) ? Config.mutedNotificationApps : []
                            delegate: Rectangle {
                                id: mChip
                                required property string modelData
                                width: mLbl.implicitWidth + 14; height: 22; radius: Config.cornerRadius
                                color: mChipM.containsMouse ? Theme.alpha(Theme.warning, 0.28) : Theme.alpha(Theme.warning, 0.14)
                                border.width: 1; border.color: Theme.alpha(Theme.warning, 0.55)
                                Text {
                                    id: mLbl; anchors.centerIn: parent
                                    text: "󰂛 " + mChip.modelData + " ×"
                                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9); font.bold: true
                                    color: Theme.warning
                                }
                                MouseArea {
                                    id: mChipM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: Config.toggleMutedNotificationApp(mChip.modelData)
                                }
                            }
                        }
                    }

                    // Snoozed Apps strip (shown when any app is snoozed, 1-click unsnooze)
                    Flow {
                        visible: centerWin.snoozedAppsList.length > 0
                        width: parent.width
                        spacing: 5

                        Text {
                            height: 22
                            verticalAlignment: Text.AlignVCenter
                            text: "Snoozed:"
                            font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9); font.bold: true
                            color: Theme.primary
                        }

                        Repeater {
                            model: centerWin.snoozedAppsList
                            delegate: Rectangle {
                                id: sChip
                                required property var modelData
                                width: sLbl.implicitWidth + 14; height: 22; radius: Config.cornerRadius
                                color: sChipM.containsMouse ? Theme.alpha(Theme.primary, 0.28) : Theme.alpha(Theme.primary, 0.14)
                                border.width: 1; border.color: Theme.alpha(Theme.primary, 0.55)
                                Text {
                                    id: sLbl; anchors.centerIn: parent
                                    text: "󰒲 " + sChip.modelData.appName + " (" + sChip.modelData.label + ") ×"
                                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9); font.bold: true
                                    color: Theme.primary
                                }
                                MouseArea {
                                    id: sChipM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: root.daemon.unsnoozeApp(sChip.modelData.appName)
                                }
                            }
                        }
                    }

                    // Empty state
                    Item {
                        visible: root.daemon.history.count === 0
                        width: parent.width
                        height: 136

                        Column {
                            anchors.centerIn: parent
                            spacing: 6
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: root.daemon.dnd ? "󰂛" : "󰂜"
                                font.family: Theme.fontFamily; font.pixelSize: Theme.sf(30)
                                color: Theme.outline
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "All caught up"
                                font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
                                color: Theme.on_surface_variant
                            }
                        }
                    }

                    // Grouped-by-app collapsible history view
                    Flickable {
                        id: groupedFlick
                        visible: root.daemon.history.count > 0 && root.daemon.groupByApp
                        width: parent.width
                        height: Math.min(centerWin.maxListHeight, groupedCol.implicitHeight)
                        contentWidth: width
                        contentHeight: groupedCol.implicitHeight
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        Column {
                            id: groupedCol
                            width: parent.width
                            spacing: 6

                            Repeater {
                                model: (root.daemon.centerOpen && root.daemon.groupByApp) ? root.daemon.buildGroupedHistory() : []
                                delegate: Column {
                                    id: grpSec
                                    required property var modelData
                                    readonly property bool multi: modelData.items.length > 1
                                    readonly property bool collapsed: multi && !!root.daemon.collapsedApps[modelData.appName]
                                    width: groupedCol.width
                                    spacing: 4

                                    // Collapsible App Group Header (shown when an app has 2+ notifications)
                                    Rectangle {
                                        visible: grpSec.multi
                                        width: parent.width
                                        height: 28
                                        radius: Config.cornerRadius
                                        color: grpHdrM.containsMouse ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.45)
                                        border.width: 1
                                        border.color: grpSec.modelData.maxUrgency === 2 ? Theme.alpha(Theme.error, 0.55) : Theme.outline_variant

                                        MouseArea {
                                            id: grpHdrM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: root.daemon.toggleAppCollapsed(grpSec.modelData.appName)
                                        }

                                        Row {
                                            anchors.left: parent.left; anchors.leftMargin: 10
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 6
                                            Text {
                                                text: grpSec.collapsed ? "▸" : "▾"
                                                color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
                                            }
                                            Image {
                                                id: grpHdrIcon
                                                visible: grpSec.modelData.icon.length > 0 && status === Image.Ready
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: 14; height: 14
                                                source: grpSec.modelData.icon
                                                sourceSize: Qt.size(28, 28)
                                                fillMode: Image.PreserveAspectFit
                                                asynchronous: true
                                            }
                                            Text {
                                                visible: grpSec.modelData.glyph.length > 0 && !grpHdrIcon.visible
                                                text: grpSec.modelData.glyph
                                                color: grpSec.modelData.maxUrgency === 2 ? Theme.error : Theme.primary
                                                font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                                            }
                                            Text {
                                                text: grpSec.modelData.appName
                                                color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10); font.bold: true
                                            }
                                            Rectangle {
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: cntG.implicitWidth + 8; height: 16; radius: Config.cornerRadius
                                                color: Theme.alpha(Theme.primary, 0.18)
                                                Text { id: cntG; anchors.centerIn: parent; text: String(grpSec.modelData.items.length); color: Theme.primary; font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9); font.bold: true }
                                            }
                                            Text {
                                                visible: grpSec.collapsed && grpSec.modelData.items.length > 0
                                                width: Math.max(40, grpSec.width - 210)
                                                elide: Text.ElideRight
                                                text: "· " + grpSec.modelData.items[0].summary
                                                color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10)
                                            }
                                        }

                                        Row {
                                            anchors.right: parent.right; anchors.rightMargin: 8
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 8

                                            Text {
                                                visible: grpSec.modelData.appName !== "System" && grpSec.modelData.appName !== "Quickshell"
                                                readonly property bool appSnoozed: (root.daemon.snoozeRev >= 0) && root.daemon.isAppSnoozed(grpSec.modelData.appName)
                                                text: "󰒲"
                                                font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                                                color: appSnoozed ? Theme.primary : (gSnzM.containsMouse ? Theme.primary : Theme.outline)
                                                MouseArea {
                                                    id: gSnzM; anchors.fill: parent; anchors.margins: -3; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                    onClicked: root.daemon.cycleAppSnooze(grpSec.modelData.appName)
                                                }
                                            }

                                            Text {
                                                visible: grpSec.modelData.appName !== "System" && grpSec.modelData.appName !== "Quickshell"
                                                readonly property bool appMuted: Config.isNotificationAppMuted(grpSec.modelData.appName)
                                                text: appMuted ? "󰂛" : "󰂚"
                                                font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                                                color: appMuted ? Theme.warning : (gMuteM.containsMouse ? Theme.primary : Theme.outline)
                                                MouseArea {
                                                    id: gMuteM; anchors.fill: parent; anchors.margins: -3; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                    onClicked: Config.toggleMutedNotificationApp(grpSec.modelData.appName)
                                                }
                                            }

                                            Text {
                                                text: "×"
                                                font.family: Theme.fontFamily; font.pixelSize: Theme.sf(14)
                                                color: gClrM.containsMouse ? Theme.error : Theme.outline
                                                MouseArea {
                                                    id: gClrM; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                    onClicked: root.daemon.removeAppHistory(grpSec.modelData.appName)
                                                }
                                            }
                                        }
                                    }

                                    // Notifications inside this app group
                                    Repeater {
                                        model: grpSec.collapsed ? [] : grpSec.modelData.items
                                        delegate: Rectangle {
                                            id: gCard
                                            required property var modelData
                                            readonly property bool isSelected: centerWin.selectedHid === modelData.hid
                                            onIsSelectedChanged: if (isSelected) Qt.callLater(() => centerWin.scrollGroupedToItem(gCard))
                                            width: grpSec.width
                                            implicitHeight: gBodyCol.implicitHeight + 14
                                            height: implicitHeight
                                            radius: Config.cornerRadius
                                            color: (isSelected || gCardM.containsMouse) ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.62)
                                            border.width: isSelected ? 2 : 1
                                            border.color: isSelected ? Theme.primary : (gCard.modelData.urgency === 2 ? Theme.alpha(Theme.error, 0.65) : Theme.outline_variant)

                                            MouseArea {
                                                id: gCardM
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    root.daemon.focusAppWindow(gCard.modelData.desktopEntry, gCard.modelData.appName);
                                                    root.daemon.closeCenter();
                                                }
                                            }

                                            Rectangle {
                                                width: 3; height: parent.height; radius: Config.cornerRadius
                                                color: gCard.modelData.urgency === 2 ? Theme.error : (gCard.modelData.urgency === 0 ? Theme.outline : Theme.primary)
                                            }

                                            Column {
                                                id: gBodyCol
                                                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                                                anchors.leftMargin: 12; anchors.rightMargin: (!grpSec.multi) ? 62 : 28; anchors.topMargin: 7
                                                spacing: 2

                                                Row {
                                                    spacing: 6
                                                    Image {
                                                        id: gCardIcon
                                                        visible: !grpSec.multi && gCard.modelData.icon.length > 0 && status === Image.Ready
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        width: 14; height: 14
                                                        source: gCard.modelData.icon
                                                        sourceSize: Qt.size(28, 28)
                                                        fillMode: Image.PreserveAspectFit
                                                        asynchronous: true
                                                    }
                                                    Text {
                                                        visible: !grpSec.multi && gCard.modelData.glyph.length > 0 && !gCardIcon.visible
                                                        text: gCard.modelData.glyph
                                                        font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                                                        color: gCard.modelData.urgency === 2 ? Theme.error : Theme.primary
                                                    }
                                                    Text {
                                                        visible: !grpSec.multi
                                                        text: gCard.modelData.appName
                                                        font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9); font.bold: true
                                                        color: Theme.on_surface_variant
                                                    }
                                                    Text {
                                                        text: (grpSec.multi ? "" : "· ") + (centerWin.ageTick >= 0 ? root.daemon.formatAge(gCard.modelData.ts) : "")
                                                        font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9)
                                                        color: Theme.outline
                                                    }
                                                }

                                                Text {
                                                    width: parent.width
                                                    visible: gCard.modelData.summary.length > 0
                                                    text: gCard.modelData.summary
                                                    textFormat: Text.PlainText
                                                    elide: Text.ElideRight
                                                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
                                                    color: Theme.foreground
                                                }

                                                Text {
                                                    width: parent.width
                                                    visible: gCard.modelData.body.length > 0
                                                    text: root.daemon.stripMarkup(gCard.modelData.body)
                                                    textFormat: Text.PlainText
                                                    wrapMode: Text.Wrap
                                                    maximumLineCount: 3
                                                    elide: Text.ElideRight
                                                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10)
                                                    color: Theme.alpha(Theme.foreground, 0.8)
                                                }
                                            }

                                            Row {
                                                anchors.top: parent.top; anchors.right: parent.right
                                                anchors.topMargin: 5; anchors.rightMargin: 8
                                                spacing: 8

                                                Text {
                                                    visible: !grpSec.multi && gCard.modelData.appName.length > 0
                                                             && gCard.modelData.appName !== "System" && gCard.modelData.appName !== "Quickshell"
                                                    readonly property bool appSnoozed: (root.daemon.snoozeRev >= 0) && root.daemon.isAppSnoozed(gCard.modelData.appName)
                                                    text: "󰒲"
                                                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                                                    color: appSnoozed ? Theme.primary : (gSingleSnzM.containsMouse ? Theme.primary : Theme.outline)
                                                    MouseArea {
                                                        id: gSingleSnzM; anchors.fill: parent; anchors.margins: -3; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                        onClicked: root.daemon.cycleAppSnooze(gCard.modelData.appName)
                                                    }
                                                }

                                                Text {
                                                    visible: !grpSec.multi && gCard.modelData.appName.length > 0
                                                             && gCard.modelData.appName !== "System" && gCard.modelData.appName !== "Quickshell"
                                                    readonly property bool appMuted: Config.isNotificationAppMuted(gCard.modelData.appName)
                                                    text: appMuted ? "󰂛" : "󰂚"
                                                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                                                    color: appMuted ? Theme.warning : (gSingleMuteM.containsMouse ? Theme.primary : Theme.outline)
                                                    MouseArea {
                                                        id: gSingleMuteM; anchors.fill: parent; anchors.margins: -3; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                        onClicked: Config.toggleMutedNotificationApp(gCard.modelData.appName)
                                                    }
                                                }

                                                Text {
                                                    text: "×"
                                                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(14)
                                                    color: gRmM.containsMouse ? Theme.error : Theme.outline
                                                    MouseArea {
                                                        id: gRmM; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                        onClicked: root.daemon.removeHistory(gCard.modelData.hid)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Flat History list (when Grouped toggle is off)
                    ListView {
                        id: historyList
                        visible: root.daemon.history.count > 0 && !root.daemon.groupByApp
                        width: parent.width
                        height: Math.min(centerWin.maxListHeight, contentHeight)
                        clip: true
                        spacing: 6
                        model: root.daemon.history
                        boundsBehavior: Flickable.StopAtBounds

                        delegate: Rectangle {
                            id: hCard
                            required property int index
                            required property int hid
                            required property string appName
                            required property string desktopEntry
                            required property string summary
                            required property string body
                            required property string icon
                            required property string glyph
                            required property int urgency
                            required property double ts
                            readonly property bool isSelected: centerWin.selectedIndex === index

                            width: ListView.view.width
                            implicitHeight: hBodyCol.implicitHeight + 16
                            height: implicitHeight
                            radius: Config.cornerRadius
                            color: (isSelected || hCardM.containsMouse) ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.62)
                            border.width: isSelected ? 2 : 1
                            border.color: isSelected ? Theme.primary : (hCard.urgency === 2 ? Theme.alpha(Theme.error, 0.65) : Theme.outline_variant)

                            MouseArea {
                                id: hCardM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.daemon.focusAppWindow(hCard.desktopEntry, hCard.appName);
                                    root.daemon.closeCenter();
                                }
                            }

                            Rectangle {
                                width: 3; height: parent.height; radius: Config.cornerRadius
                                color: hCard.urgency === 2 ? Theme.error : (hCard.urgency === 0 ? Theme.outline : Theme.primary)
                            }

                            Column {
                                id: hBodyCol
                                anchors.left: parent.left; anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.leftMargin: 12; anchors.rightMargin: 62; anchors.topMargin: 8
                                spacing: 3

                                Row {
                                    spacing: 6
                                    Image {
                                        id: hCardIcon
                                        visible: hCard.icon.length > 0 && status === Image.Ready
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 14; height: 14
                                        source: hCard.icon
                                        sourceSize: Qt.size(28, 28)
                                        fillMode: Image.PreserveAspectFit
                                        asynchronous: true
                                    }
                                    Text {
                                        visible: hCard.glyph.length > 0 && !hCardIcon.visible
                                        text: hCard.glyph
                                        font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                                        color: hCard.urgency === 2 ? Theme.error : Theme.primary
                                    }
                                    Text {
                                        text: hCard.appName
                                        font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9); font.bold: true
                                        color: Theme.on_surface_variant
                                    }
                                    Text {
                                        text: "· " + (centerWin.ageTick >= 0 ? root.daemon.formatAge(hCard.ts) : "")
                                        font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9)
                                        color: Theme.outline
                                    }
                                }

                                Text {
                                    width: parent.width
                                    visible: hCard.summary.length > 0
                                    text: hCard.summary
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
                                    color: Theme.foreground
                                }

                                Text {
                                    width: parent.width
                                    visible: hCard.body.length > 0
                                    text: root.daemon.stripMarkup(hCard.body)
                                    textFormat: Text.PlainText
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 3
                                    elide: Text.ElideRight
                                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10)
                                    color: Theme.alpha(Theme.foreground, 0.8)
                                }
                            }

                            Row {
                                anchors.top: parent.top; anchors.right: parent.right
                                anchors.topMargin: 6; anchors.rightMargin: 8
                                spacing: 8

                                Text {
                                    visible: hCard.appName.length > 0 && hCard.appName !== "System" && hCard.appName !== "Quickshell"
                                    readonly property bool appSnoozed: (root.daemon.snoozeRev >= 0) && root.daemon.isAppSnoozed(hCard.appName)
                                    text: "󰒲"
                                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                                    color: appSnoozed ? Theme.primary : (snzAppM.containsMouse ? Theme.primary : Theme.outline)
                                    MouseArea {
                                        id: snzAppM; anchors.fill: parent; anchors.margins: -3; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: root.daemon.cycleAppSnooze(hCard.appName)
                                    }
                                }

                                Text {
                                    visible: hCard.appName.length > 0 && hCard.appName !== "System" && hCard.appName !== "Quickshell"
                                    readonly property bool appMuted: Config.isNotificationAppMuted(hCard.appName)
                                    text: appMuted ? "󰂛" : "󰂚"
                                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                                    color: appMuted ? Theme.warning : (muteAppM.containsMouse ? Theme.primary : Theme.outline)
                                    MouseArea {
                                        id: muteAppM; anchors.fill: parent; anchors.margins: -3; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: Config.toggleMutedNotificationApp(hCard.appName)
                                    }
                                }

                                Text {
                                    text: "×"
                                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(14)
                                    color: rmHM.containsMouse ? Theme.error : Theme.outline
                                    MouseArea {
                                        id: rmHM; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: root.daemon.removeHistory(hCard.hid)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
