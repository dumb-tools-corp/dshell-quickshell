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

            // Ordered list of currently visible notification HIDs across expanded app groups.
            readonly property var visibleNavHids: {
                if (!root.daemon) return [];
                const _rev = root.daemon.historyRev + root.daemon.groupsRev;
                const groups = Array.isArray(root.daemon.groupedHistory) ? root.daemon.groupedHistory : [];
                const out = [];
                for (let g = 0; g < groups.length; g++) {
                    const grp = groups[g];
                    if (!grp || !grp.expanded || !Array.isArray(grp.items)) continue;
                    for (let i = 0; i < grp.items.length; i++) {
                        out.push(grp.items[i].hid);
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

            readonly property bool bottomMode: ShellState.notificationsAtBottom

            visible: open || _closing
            screen: root.daemon ? root.daemon.targetScreen : null
            anchors.top: !bottomMode
            anchors.bottom: bottomMode
            anchors.right: true
            margins.top: ShellState.notificationTopMargin
            margins.bottom: ShellState.notificationBottomMargin
            margins.right: ShellState.notificationRightMargin
            implicitWidth: Math.min(364, screen ? Math.max(280, screen.width - Theme.popupGapLeft - Theme.popupGapRight) : 364)
            implicitHeight: Math.min(maxCenterHeight, Math.ceil(centerCol.implicitHeight) + 28)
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
                            historyList.scrollToHid(centerWin.selectedHid);
                        }
                        ev.accepted = true;
                    } else if (ev.key === Qt.Key_Up || ev.key === Qt.Key_K) {
                        if (navLen > 0) {
                            centerWin.selectedIndex = centerWin.selectedIndex <= 0 ? (navLen - 1) : (centerWin.selectedIndex - 1);
                            historyList.scrollToHid(centerWin.selectedHid);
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

            HyprlandFocusGrab {
                windows: centerWin.grabWindows
                active: centerWin.open && centerWin.visible
                onCleared: if (root.daemon) root.daemon.closeCenter()
            }

            Rectangle {
                id: centerFrame
                width: parent.width
                height: parent.height
                y: centerWin._animShown ? 0 : (centerWin.bottomMode ? 8 : -8)
                opacity: centerWin._animShown ? 1.0 : 0.0
                scale: centerWin._animShown ? 1.0 : 0.975
                transformOrigin: centerWin.bottomMode ? Item.BottomRight : Item.TopRight
                Behavior on y { NumberAnimation { duration: centerWin._animShown ? 175 : 130; easing.type: centerWin._animShown ? Easing.OutCubic : Easing.InCubic } }
                Behavior on opacity { NumberAnimation { duration: centerWin._animShown ? 160 : 120; easing.type: centerWin._animShown ? Easing.OutCubic : Easing.InCubic } }
                Behavior on scale { NumberAnimation { duration: centerWin._animShown ? 175 : 130; easing.type: centerWin._animShown ? Easing.OutCubic : Easing.InCubic } }
                color: Theme.surface
                border.width: Theme.popupBorderWidth
                border.color: Theme.popupBorderColor
                radius: Theme.notifRadius

                Column {
                    id: centerCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 14
                    spacing: 10

                    NotificationCenterHeader {
                        width: parent.width
                        daemon: root.daemon
                        ageTick: centerWin.ageTick
                    }

                    // Scheduled Summary card (shown when deferred notifications exist)
                    Rectangle {
                        id: summaryCard
                        visible: !!root.daemon && root.daemon.summaryCount > 0
                        width: parent.width
                        height: summaryCol.implicitHeight + 20
                        radius: Theme.notifRadius
                        color: Theme.alpha(Theme.primary, Theme.isDark ? 0.12 : 0.08)
                        border.width: 1
                        border.color: Theme.alpha(Theme.primary, 0.45)

                        readonly property string queuedAppsPreview: {
                            const _rev = root.daemon ? root.daemon.summaryRev : 0;
                            const q = (root.daemon && Array.isArray(root.daemon.summaryQueue)) ? root.daemon.summaryQueue : [];
                            const seen = {};
                            const names = [];
                            for (let i = 0; i < q.length; i++) {
                                const app = String((q[i] && q[i].appName) || "System");
                                const k = app.toLowerCase();
                                if (!seen[k]) {
                                    seen[k] = true;
                                    names.push(app);
                                }
                            }
                            if (names.length === 0) return "";
                            const shown = names.slice(0, 3).join(", ");
                            return names.length > 3 ? (shown + " +" + (names.length - 3)) : shown;
                        }

                        Column {
                            id: summaryCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 10
                            spacing: 6

                            Item {
                                width: parent.width
                                height: 24

                                Row {
                                    anchors.left: parent.left
                                    anchors.right: deliverBtn.left
                                    anchors.rightMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 6

                                    M3Icon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        icon: "schedule"
                                        size: Theme.sf(14)
                                        color: Theme.primary
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "Scheduled Summary"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSmall
                                        font.bold: true
                                        color: Theme.foreground
                                    }

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: Math.max(20, sumCountLbl.implicitWidth + 10)
                                        height: 18
                                        radius: Theme.controlRadius
                                        color: Theme.primary

                                        Text {
                                            id: sumCountLbl
                                            anchors.centerIn: parent
                                            text: String(root.daemon ? root.daemon.summaryCount : 0)
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.sf(9)
                                            font.bold: true
                                            color: Theme.on_primary
                                        }
                                    }
                                }

                                Rectangle {
                                    id: deliverBtn
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: deliverLbl.implicitWidth + 16
                                    height: 24
                                    radius: Theme.controlRadius
                                    color: deliverM.containsMouse ? Theme.primary : Theme.surface
                                    border.width: 1
                                    border.color: Theme.primary
                                    Accessible.role: Accessible.Button
                                    Accessible.name: "Deliver scheduled summary now"

                                    Text {
                                        id: deliverLbl
                                        anchors.centerIn: parent
                                        text: "Deliver Now"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.sf(9)
                                        font.bold: true
                                        color: deliverM.containsMouse ? Theme.on_primary : Theme.primary
                                    }

                                    MouseArea {
                                        id: deliverM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: if (root.daemon) root.daemon.deliverSummaryNow()
                                    }
                                }
                            }

                            Text {
                                width: parent.width
                                text: {
                                    const _rev = root.daemon ? root.daemon.summaryRev : 0;
                                    const times = (root.daemon && typeof root.daemon.summaryTimes === "function")
                                        ? root.daemon.summaryTimes()
                                        : ["09:00", "18:00"];
                                    const sched = times.length > 0 ? ("At " + times.join(" · ")) : "Manual delivery";
                                    return summaryCard.queuedAppsPreview.length > 0
                                        ? (summaryCard.queuedAppsPreview + " · " + sched)
                                        : sched;
                                }
                                elide: Text.ElideRight
                                maximumLineCount: 1
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(9)
                                color: Theme.on_surface_variant
                            }
                        }
                    }

                    // Empty state
                    Item {
                        visible: !!root.daemon && root.daemon.history.count === 0 && root.daemon.summaryCount === 0
                        width: parent.width
                        height: 136

                        Column {
                            anchors.centerIn: parent
                            spacing: 6
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: Theme.icon("notifications_none")
                                font.family: Theme.iconFontFor("notifications_none"); font.pixelSize: Theme.sf(30)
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

                    // Grouped history stacks list
                    NotificationCenterFlatList {
                        id: historyList
                        width: parent.width
                        daemon: root.daemon
                        selectedIndex: centerWin.selectedIndex
                        selectedHid: centerWin.selectedHid
                        ageTick: centerWin.ageTick
                        maxListHeight: Math.max(120, centerWin.maxListHeight - (summaryCard.visible ? (summaryCard.height + 10) : 0))
                    }
                }
            }
        }
    }
}
