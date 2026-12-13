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

                    // Empty state
                    Item {
                        visible: !!root.daemon && root.daemon.history.count === 0
                        width: parent.width
                        height: 136

                        Column {
                            anchors.centerIn: parent
                            spacing: 6
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: Theme.icon((root.daemon && root.daemon.dnd) ? "󰂛" : "󰂜")
                                font.family: Theme.iconFontFor((root.daemon && root.daemon.dnd) ? "󰂛" : "󰂜"); font.pixelSize: Theme.sf(30)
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
                    NotificationCenterGroupedList {
                        id: groupedFlick
                        width: parent.width
                        daemon: root.daemon
                        selectedHid: centerWin.selectedHid
                        ageTick: centerWin.ageTick
                        maxListHeight: centerWin.maxListHeight
                    }

                    // Flat History list (when Grouped toggle is off)
                    NotificationCenterFlatList {
                        id: historyList
                        width: parent.width
                        daemon: root.daemon
                        selectedIndex: centerWin.selectedIndex
                        ageTick: centerWin.ageTick
                        maxListHeight: centerWin.maxListHeight
                    }
                }
            }
        }
    }
}
