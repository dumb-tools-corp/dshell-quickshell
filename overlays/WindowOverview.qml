import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import ".."
import "../services"

// Clean Horizontal Workspace Carousel Mission Control (Material 3 Expressive + Brutalist).
// - Active desktop centered with adjacent desktops peeking left & right + "+" new desktop button.
// - Pure, borderless live window previews (no colored borders or permanent titlebars;
//   minimal floating close/caption only on hover).
// - Drag-and-drop windows between desktops; BaseDialog confirmation for Close All.
Scope {
    id: root

    property bool open: false
    property bool windowLoaded: false
    property string query: ""
    property string appFilter: ""
    property var toplevelMap: ({})
    property int activeWsIndex: 0
    property int extraMaxWs: 0

    // Close-all BaseDialog state
    property int pendingCloseAllWsId: -1
    property int pendingCloseAllCount: 0

    // Drag-and-drop window-to-workspace state
    property bool dragging: false
    property var dragClient: null
    property real dragX: 0
    property real dragY: 0
    property int dragHoverWsId: -1

    function normAddr(a) {
        return String(a || "").trim().replace(/^0x/i, "").toLowerCase();
    }

    function iconFor(cls) {
        const c = String(cls || "").trim();
        if (!c) return "";
        const tries = [c, c.toLowerCase(), c.replace(/\s+/g, "-").toLowerCase()];
        for (let i = 0; i < tries.length; i++) {
            const p = Quickshell.iconPath(tries[i], true);
            if (p && p.length > 0) return p;
        }
        return "";
    }

    function rebuildToplevelMap() {
        const next = {};
        if (Hyprland.toplevels && Hyprland.toplevels.values) {
            const vals = Hyprland.toplevels.values;
            for (let i = 0; i < vals.length; i++) {
                const tl = vals[i];
                if (tl && tl.address && tl.wayland) {
                    next[normAddr(tl.address)] = tl.wayland;
                }
            }
        }
        root.toplevelMap = next;
    }

    function findWaylandToplevel(addr) {
        const key = normAddr(addr);
        return key ? (root.toplevelMap[key] || null) : null;
    }

    function _matchesAppFilter(client, filter) {
        const f = String(filter || "").trim().toLowerCase().replace(/\.desktop$/, "");
        if (!f) return true;
        if (!client) return false;
        const c1 = String(client.className || "").trim().toLowerCase().replace(/\.desktop$/, "");
        const c2 = String(client.initialClass || "").trim().toLowerCase().replace(/\.desktop$/, "");
        if (c1 === f || c2 === f) return true;
        const fTail = f.indexOf(".") >= 0 ? f.slice(f.lastIndexOf(".") + 1) : f;
        const c1Tail = c1.indexOf(".") >= 0 ? c1.slice(c1.lastIndexOf(".") + 1) : c1;
        const c2Tail = c2.indexOf(".") >= 0 ? c2.slice(c2.lastIndexOf(".") + 1) : c2;
        if (fTail.length >= 2 && (c1Tail === fTail || c2Tail === fTail)) return true;
        if (f.length >= 3 && (c1.indexOf(f) >= 0 || c2.indexOf(f) >= 0)) return true;
        return false;
    }

    readonly property var workspaceModels: {
        if (!root.open) return [];
        const all = Array.isArray(ShellState.hyprClients) ? ShellState.hyprClients : [];
        const q = root.query.trim().toLowerCase();
        const af = root.appFilter.trim();
        const filtering = q.length > 0 || af.length > 0;
        const focusedWs = Hyprland.focusedWorkspace ? Number(Hyprland.focusedWorkspace.id) : 1;

        let maxWs = Math.max(2, Math.min(10, Number(Config.workspaceCount) || 5), focusedWs, root.extraMaxWs);
        const byWs = {};
        for (let i = 0; i < all.length; i++) {
            const c = all[i];
            if (!c || c.minimized) continue;
            const wsId = Number(c.wsId) || 1;
            if (wsId <= 0) continue;
            if (wsId > maxWs) maxWs = wsId;
            if (af.length > 0 && !root._matchesAppFilter(c, af)) continue;
            const hay = (String(c.title || "") + " " + String(c.className || "") + " desktop " + wsId + " ws" + wsId).toLowerCase();
            if (q.length > 0 && hay.indexOf(q) < 0) continue;
            if (!byWs[wsId]) byWs[wsId] = [];
            byWs[wsId].push(c);
        }

        const out = [];
        for (let id = 1; id <= maxWs; id++) {
            const list = byWs[id] || [];
            if (filtering && list.length === 0) continue;
            out.push({ id: id, label: "Desktop " + id, clients: list });
        }
        if (out.length === 0) {
            out.push({ id: Math.max(1, focusedWs), label: "Desktop " + Math.max(1, focusedWs), clients: [] });
        }
        return out;
    }

    readonly property int nextNewWorkspaceId: {
        const list = root.workspaceModels;
        let maxId = 0;
        for (let i = 0; i < list.length; i++) {
            if (list[i].id > maxId) maxId = list[i].id;
        }
        return maxId + 1;
    }

    function indexForWorkspaceId(wsId) {
        const list = root.workspaceModels;
        for (let i = 0; i < list.length; i++) {
            if (list[i].id === wsId) return i;
        }
        return 0;
    }

    function selectWorkspaceIndex(idx) {
        const maxIdx = Math.max(0, root.workspaceModels.length - 1);
        root.activeWsIndex = Math.max(0, Math.min(maxIdx, idx));
    }

    function focusWorkspace(wsId) {
        Hyprland.dispatch("hl.dsp.focus({ workspace = " + Number(wsId) + " })");
        root.doClose();
    }

    function requestCloseAllInWorkspace(wsId, count) {
        if (count <= 0) return;
        root.pendingCloseAllWsId = wsId;
        root.pendingCloseAllCount = count;
    }

    function confirmCloseAllInWorkspace() {
        const wsId = root.pendingCloseAllWsId;
        root.pendingCloseAllWsId = -1;
        root.pendingCloseAllCount = 0;
        if (wsId <= 0) return;
        const list = root.workspaceModels;
        for (let i = 0; i < list.length; i++) {
            if (list[i].id === wsId) {
                const clients = list[i].clients;
                for (let j = 0; j < clients.length; j++) {
                    Hyprland.dispatch("hl.dsp.window.close({ window = 'address:" + clients[j].address + "' })");
                }
                return;
            }
        }
    }

    function createAndSelectWorkspace() {
        const nid = root.nextNewWorkspaceId;
        root.extraMaxWs = Math.max(root.extraMaxWs, nid);
        Qt.callLater(() => root.selectWorkspaceIndex(root.indexForWorkspaceId(nid)));
    }

    function moveWindowToWorkspace(client, targetWsId) {
        if (!client || !client.address || targetWsId <= 0) return;
        const wsNum = Number(targetWsId);
        if (wsNum > root.extraMaxWs) root.extraMaxWs = wsNum;
        Hyprland.dispatch("hl.dsp.window.move({ workspace = " + wsNum + ", silent = true, window = 'address:" + client.address + "' })");
        Qt.callLater(() => root.selectWorkspaceIndex(root.indexForWorkspaceId(wsNum)));
    }

    function cancelDrag() {
        root.dragging = false;
        root.dragClient = null;
        root.dragHoverWsId = -1;
    }

    Timer {
        id: teardownTimer
        interval: 15000
        repeat: false
        onTriggered: {
            if (!root.open) root.windowLoaded = false;
        }
    }

    Timer {
        id: toplevelResyncTimer
        interval: 90
        repeat: false
        onTriggered: {
            if (!root.open) return;
            Hyprland.refreshToplevels();
            root.rebuildToplevelMap();
        }
    }

    Connections {
        target: Hyprland.toplevels
        ignoreUnknownSignals: true
        function onValuesChanged() {
            if (root.open) root.rebuildToplevelMap();
        }
    }

    function doOpen() {
        if (ShellState.screenLocked) return;
        teardownTimer.stop();
        root.cancelDrag();
        root.pendingCloseAllWsId = -1;
        root.query = "";
        root.appFilter = "";
        root.extraMaxWs = 0;
        Hyprland.refreshToplevels();
        root.rebuildToplevelMap();
        root.windowLoaded = true;
        root.open = true;
        const focusedWs = Hyprland.focusedWorkspace ? Number(Hyprland.focusedWorkspace.id) : 1;
        root.activeWsIndex = root.indexForWorkspaceId(focusedWs);
        toplevelResyncTimer.restart();
    }

    function openForApp(className) {
        if (ShellState.screenLocked) return;
        teardownTimer.stop();
        root.cancelDrag();
        root.pendingCloseAllWsId = -1;
        root.query = "";
        root.appFilter = String(className || "").trim();
        root.extraMaxWs = 0;
        Hyprland.refreshToplevels();
        root.rebuildToplevelMap();
        root.windowLoaded = true;
        root.open = true;
        const focusedWs = Hyprland.focusedWorkspace ? Number(Hyprland.focusedWorkspace.id) : 1;
        const focusedIdx = root.indexForWorkspaceId(focusedWs);
        const list = root.workspaceModels;
        if (list[focusedIdx] && list[focusedIdx].clients && list[focusedIdx].clients.length > 0) {
            root.activeWsIndex = focusedIdx;
        } else {
            root.activeWsIndex = 0;
        }
        toplevelResyncTimer.restart();
    }

    function clearAppFilter() {
        root.appFilter = "";
        const focusedWs = Hyprland.focusedWorkspace ? Number(Hyprland.focusedWorkspace.id) : 1;
        Qt.callLater(() => root.selectWorkspaceIndex(root.indexForWorkspaceId(focusedWs)));
    }

    function doClose() {
        root.cancelDrag();
        root.pendingCloseAllWsId = -1;
        root.open = false;
        root.query = "";
        root.appFilter = "";
        if (root.windowLoaded) teardownTimer.restart();
    }

    function doToggle() {
        if (root.open) doClose();
        else doOpen();
    }

    LazyLoader {
        active: root.windowLoaded

        PanelWindow {
            id: ovWin
            visible: root.open
            screen: ShellState.focusedScreen || (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
            anchors { top: true; bottom: true; left: true; right: true }
            color: Theme.alpha(Theme.background, 0.72)
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-overview"
            WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            readonly property real cardSpacing: 24
            readonly property real wsCardW: Math.max(540, Math.min(1200, Math.round(ovWin.width * 0.70)))
            readonly property real wsCardH: Math.max(380, Math.round(ovWin.height * 0.75))
            readonly property real centerOffsetX: Math.round((ovWin.width - wsCardW) / 2)
            readonly property real trackX: centerOffsetX - root.activeWsIndex * (wsCardW + cardSpacing)

            function computeDropTargetWs(gx, gy) {
                const cy = carouselArea.y;
                const ch = carouselArea.height;
                if (gy < cy - 24 || gy > cy + ch + 24) return -1;
                const relX = gx - carouselTrack.x;
                const stride = ovWin.wsCardW + ovWin.cardSpacing;
                const count = root.workspaceModels.length;
                for (let i = 0; i < count; i++) {
                    const left = i * stride;
                    if (relX >= left - 8 && relX <= left + ovWin.wsCardW + 8) {
                        return root.workspaceModels[i].id;
                    }
                }
                const plusLeft = count * stride;
                if (relX >= plusLeft - 16 && relX <= plusLeft + 168) {
                    return 0;
                }
                return -1;
            }

            onVisibleChanged: {
                if (visible) {
                    Qt.callLater(() => {
                        if (root.open) focusScope.forceActiveFocus();
                    });
                }
            }

            MouseArea {
                anchors.fill: parent
                onClicked: root.doClose()
                onWheel: (w) => {
                    const delta = Math.abs(w.angleDelta.x) > Math.abs(w.angleDelta.y) ? w.angleDelta.x : w.angleDelta.y;
                    if (delta < -20) root.selectWorkspaceIndex(root.activeWsIndex + 1);
                    else if (delta > 20) root.selectWorkspaceIndex(root.activeWsIndex - 1);
                }
            }

            FocusScope {
                id: focusScope
                anchors.fill: parent
                focus: root.open && root.pendingCloseAllWsId < 0

                Keys.onEscapePressed: (ev) => { ev.accepted = true; root.doClose(); }
                Keys.onLeftPressed: (ev) => {
                    ev.accepted = true;
                    root.selectWorkspaceIndex(root.activeWsIndex - 1);
                }
                Keys.onRightPressed: (ev) => {
                    ev.accepted = true;
                    root.selectWorkspaceIndex(root.activeWsIndex + 1);
                }
                Keys.onReturnPressed: (ev) => {
                    ev.accepted = true;
                    const ws = root.workspaceModels[root.activeWsIndex];
                    if (ws) root.focusWorkspace(ws.id);
                }

                // ---- Subtle top header: App Exposé filter pill + workspace selector chips ----
                Row {
                    id: topBar
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    anchors.topMargin: 22
                    spacing: 8

                    // App Exposé filter pill + "Show All Windows" button
                    Rectangle {
                        visible: root.appFilter.length > 0
                        width: exposeRow.implicitWidth + 16
                        height: 28
                        radius: Theme.windowRounding
                        color: Theme.primaryContainer
                        border.width: 1
                        border.color: Theme.primary

                        Row {
                            id: exposeRow
                            anchors.centerIn: parent
                            spacing: 6

                            BaseIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                icon: "filter"
                                size: Theme.sf(13)
                                color: Theme.on_primary_container
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Exposé · " + root.appFilter
                                color: Theme.on_primary_container
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(11)
                                font.weight: Font.DemiBold
                            }

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: showAllLbl.implicitWidth + 12
                                height: 20
                                radius: Theme.windowRounding
                                color: showAllM.containsMouse ? Theme.primary : Theme.surfaceContainerHigh
                                border.width: 1
                                border.color: Theme.primary

                                Text {
                                    id: showAllLbl
                                    anchors.centerIn: parent
                                    text: "Show All Windows"
                                    color: showAllM.containsMouse ? Theme.on_primary : Theme.foreground
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(9)
                                    font.bold: true
                                }

                                MouseArea {
                                    id: showAllM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.clearAppFilter()
                                }
                            }
                        }
                    }

                    Repeater {
                        model: root.workspaceModels
                        delegate: Rectangle {
                            id: wsChip
                            required property var modelData
                            required property int index
                            readonly property bool isCur: index === root.activeWsIndex

                            width: Math.max(30, chipLbl.implicitWidth + 18)
                            height: 28
                            radius: Theme.windowRounding
                            color: isCur
                                ? Theme.secondaryContainer
                                : (chipM.containsMouse ? Theme.surfaceContainerHigh : Theme.alpha(Theme.surfaceContainer, 0.78))
                            border.width: 1
                            border.color: isCur ? Theme.foreground : Theme.outline_variant

                            Text {
                                id: chipLbl
                                anchors.centerIn: parent
                                text: String(wsChip.modelData.id)
                                color: wsChip.isCur ? Theme.on_secondary_container : Theme.foreground
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(11)
                                font.weight: wsChip.isCur ? Font.DemiBold : Font.Normal
                            }

                            MouseArea {
                                id: chipM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.selectWorkspaceIndex(wsChip.index)
                                onDoubleClicked: root.focusWorkspace(wsChip.modelData.id)
                            }
                        }
                    }
                }

                // ---- Horizontal Workspace Carousel ----
                Item {
                    id: carouselArea
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: 8
                    height: ovWin.wsCardH

                    Item {
                        id: carouselTrack
                        x: ovWin.trackX
                        y: 0
                        height: parent.height
                        width: (root.workspaceModels.length + 1) * (ovWin.wsCardW + ovWin.cardSpacing)

                        Behavior on x {
                            enabled: !Config.reducedMotion
                            SpringAnimation {
                                spring: 3.8
                                damping: 0.42
                                epsilon: 0.5
                            }
                        }

                        Repeater {
                            model: root.workspaceModels
                            delegate: Rectangle {
                                id: wsPanel
                                required property var modelData
                                required property int index

                                readonly property bool isActive: index === root.activeWsIndex
                                readonly property bool isDropTarget: root.dragging && root.dragHoverWsId === modelData.id
                                readonly property int winCount: modelData.clients.length
                                readonly property color panelFill: isDropTarget
                                    ? Theme.surfaceContainerHigh
                                    : (isActive ? Theme.surfaceContainerLow : Theme.surfaceContainerLowest)
                                property bool menuOpen: false

                                x: index * (ovWin.wsCardW + ovWin.cardSpacing)
                                y: 0
                                width: ovWin.wsCardW
                                height: ovWin.wsCardH
                                radius: Theme.popupRadius
                                color: panelFill
                                border.width: isDropTarget ? 2 : 1
                                border.color: isDropTarget
                                    ? Theme.primary
                                    : (isActive ? Theme.alpha(Theme.foreground, 0.14) : Theme.alpha(Theme.foreground, 0.07))
                                opacity: isActive || isDropTarget ? 0.96 : 0.72
                                scale: isActive || isDropTarget ? 1.0 : 0.94
                                clip: true

                                Behavior on opacity { NumberAnimation { duration: Theme.motionFastEffectsDuration } }
                                Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
                                Behavior on scale {
                                    enabled: !Config.reducedMotion
                                    SpringAnimation {
                                        spring: 4.2
                                        damping: 0.40
                                        epsilon: 0.002
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: {
                                        wsPanel.menuOpen = false;
                                        if (!wsPanel.isActive) {
                                            root.selectWorkspaceIndex(wsPanel.index);
                                        } else {
                                            root.focusWorkspace(wsPanel.modelData.id);
                                        }
                                    }
                                }

                                // ---- Minimal Workspace Header (neutral pill + close-all button) ----
                                RowLayout {
                                    id: wsHeader
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.leftMargin: 18
                                    anchors.rightMargin: 18
                                    anchors.topMargin: 14
                                    height: 32
                                    spacing: 10

                                    Rectangle {
                                        Layout.preferredWidth: pillRow.implicitWidth + 20
                                        Layout.preferredHeight: 30
                                        radius: Theme.radiusPill
                                        color: pillM.containsMouse || wsPanel.menuOpen
                                            ? Theme.surfaceContainerHighest
                                            : Theme.surfaceContainerHigh
                                        border.width: 1
                                        border.color: Theme.alpha(Theme.foreground, 0.18)

                                        RowLayout {
                                            id: pillRow
                                            anchors.centerIn: parent
                                            spacing: 5

                                            Text {
                                                text: wsPanel.modelData.label
                                                color: Theme.foreground
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fontSizeSmall
                                                font.weight: Font.Medium
                                            }

                                            BaseIcon {
                                                visible: wsPanel.isActive
                                                icon: wsPanel.menuOpen ? "chevron-up" : "chevron-down"
                                                size: Theme.sf(14)
                                                color: Theme.on_surface_variant
                                            }
                                        }

                                        MouseArea {
                                            id: pillM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (!wsPanel.isActive) root.selectWorkspaceIndex(wsPanel.index);
                                                else wsPanel.menuOpen = !wsPanel.menuOpen;
                                            }
                                        }
                                    }

                                    Rectangle {
                                        visible: wsPanel.isDropTarget
                                        Layout.preferredWidth: dropLbl.implicitWidth + 16
                                        Layout.preferredHeight: 24
                                        radius: Theme.radiusPill
                                        color: Theme.inverseSurface

                                        Text {
                                            id: dropLbl
                                            anchors.centerIn: parent
                                            text: "Drop to move here"
                                            color: Theme.on_inverse_surface
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.sf(10)
                                            font.weight: Font.Medium
                                        }
                                    }

                                    Item { Layout.fillWidth: true }

                                    BaseIconButton {
                                        visible: wsPanel.isActive && wsPanel.winCount > 0
                                        icon: "x"
                                        variant: "tonal"
                                        buttonSize: 30
                                        iconSize: Theme.sf(14)
                                        accessibleName: "Close all windows in " + wsPanel.modelData.label
                                        onClicked: root.requestCloseAllInWorkspace(wsPanel.modelData.id, wsPanel.winCount)
                                    }
                                }

                                // ---- Pure, Borderless Window Previews Grid ----
                                Item {
                                    id: gridWrap
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.top: wsHeader.bottom
                                    anchors.bottom: parent.bottom
                                    anchors.margins: 20
                                    anchors.topMargin: 16

                                    Column {
                                        visible: wsPanel.winCount === 0
                                        anchors.centerIn: parent
                                        spacing: 8

                                        BaseIcon {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            icon: "monitor"
                                            size: Theme.sf(32)
                                            color: Theme.alpha(Theme.on_surface_variant, 0.45)
                                        }
                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: wsPanel.isDropTarget
                                                ? ("Drop window into " + wsPanel.modelData.label)
                                                : ("Empty · Click to switch to " + wsPanel.modelData.label)
                                            color: Theme.on_surface_variant
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fontSizeSmall
                                        }
                                    }

                                    readonly property int cols: wsPanel.winCount <= 1 ? 1 : (wsPanel.winCount <= 4 ? 2 : 3)
                                    readonly property int rows: Math.max(1, Math.ceil(wsPanel.winCount / cols))
                                    readonly property real gap: 18
                                    readonly property real maxCardW: wsPanel.winCount === 1
                                        ? Math.min(gridWrap.width * 0.78, 800)
                                        : (gridWrap.width - (cols - 1) * gap) / cols
                                    readonly property real maxCardH: wsPanel.winCount === 1
                                        ? Math.min(gridWrap.height * 0.84, 500)
                                        : Math.min((gridWrap.height - (rows - 1) * gap) / rows, maxCardW * 0.68)

                                    Repeater {
                                        model: wsPanel.modelData.clients
                                        delegate: Item {
                                            id: winSlot
                                            required property var modelData
                                            required property int index

                                            readonly property int rowIdx: Math.floor(index / gridWrap.cols)
                                            readonly property int colIdx: index % gridWrap.cols
                                            readonly property int itemsInRow: Math.min(gridWrap.cols, wsPanel.winCount - rowIdx * gridWrap.cols)
                                            readonly property real rowTotalW: itemsInRow * gridWrap.maxCardW + Math.max(0, itemsInRow - 1) * gridWrap.gap
                                            readonly property real totalGridH: gridWrap.rows * gridWrap.maxCardH + Math.max(0, gridWrap.rows - 1) * gridWrap.gap

                                            readonly property bool isBeingDragged: root.dragging && root.dragClient && root.dragClient.address === modelData.address
                                            readonly property var wlHandle: root.open ? root.findWaylandToplevel(modelData.address) : null
                                            readonly property string appIcon: root.iconFor(modelData.className)
                                            readonly property bool hovered: cardDragArea.containsMouse || winClsM.containsMouse

                                            x: Math.round((gridWrap.width - rowTotalW) / 2 + colIdx * (gridWrap.maxCardW + gridWrap.gap))
                                            y: Math.round((gridWrap.height - totalGridH) / 2 + rowIdx * (gridWrap.maxCardH + gridWrap.gap))
                                            width: Math.round(gridWrap.maxCardW)
                                            height: Math.round(gridWrap.maxCardH)
                                            opacity: isBeingDragged ? 0.25 : 1.0
                                            scale: hovered && !isBeingDragged ? 1.018 : 1.0

                                            Behavior on scale {
                                                enabled: !Config.reducedMotion
                                                SpringAnimation {
                                                    spring: 4.6
                                                    damping: 0.36
                                                    epsilon: 0.002
                                                }
                                            }

                                            // Pure window preview container (no titlebar, no colored border)
                                            Rectangle {
                                                id: wCard
                                                anchors.fill: parent
                                                radius: Theme.cardRadius
                                                color: Theme.background
                                                clip: true

                                                ScreencopyView {
                                                    id: preview
                                                    anchors.fill: parent
                                                    captureSource: winSlot.wlHandle
                                                    // Capture one fresh frame per window then stop streaming so transitions stay silky fast
                                                    live: root.open && ovWin.visible && winSlot.wlHandle !== null && !preview.hasContent
                                                    paintCursor: false
                                                    constraintSize: Qt.size(
                                                        Math.max(160, Math.round(wCard.width)),
                                                        Math.max(100, Math.round(wCard.height))
                                                    )
                                                }

                                                // Subtle fallback only while first Wayland frame arrives
                                                Item {
                                                    visible: !preview.hasContent
                                                    anchors.fill: parent

                                                    AppIcon {
                                                        id: fallbackImg
                                                        visible: status === Image.Ready && winSlot.appIcon.length > 0
                                                        anchors.centerIn: parent
                                                        width: 42; height: 42
                                                        size: 42
                                                        source: winSlot.appIcon
                                                    }
                                                    Text {
                                                        visible: !fallbackImg.visible
                                                        anchors.centerIn: parent
                                                        text: String(winSlot.modelData.className || winSlot.modelData.title || "?").charAt(0).toUpperCase()
                                                        color: Theme.on_surface_variant
                                                        opacity: 0.45
                                                        font.family: Theme.fontFamily
                                                        font.pixelSize: Theme.sf(28)
                                                        font.weight: Font.Medium
                                                    }
                                                }

                                                // Crisp 0px brutalist hairline border
                                                Rectangle {
                                                    anchors.fill: parent
                                                    color: "transparent"
                                                    border.width: winSlot.hovered ? 1.5 : 1
                                                    border.color: winSlot.hovered
                                                        ? Theme.alpha(Theme.foreground, 0.36)
                                                        : Theme.alpha(Theme.foreground, 0.12)
                                                }

                                                // Click to focus, middle-click to close, drag to move across desktops
                                                MouseArea {
                                                    id: cardDragArea
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                                    cursorShape: root.dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor

                                                    property real pressGx: 0
                                                    property real pressGy: 0
                                                    property bool movedPastThreshold: false

                                                    onPressed: (m) => {
                                                        if (m.button === Qt.MiddleButton) {
                                                            Hyprland.dispatch("hl.dsp.window.close({ window = 'address:" + winSlot.modelData.address + "' })");
                                                            return;
                                                        }
                                                        const gp = mapToItem(focusScope, m.x, m.y);
                                                        pressGx = gp.x;
                                                        pressGy = gp.y;
                                                        movedPastThreshold = false;
                                                    }
                                                    onPositionChanged: (m) => {
                                                        if (!(m.buttons & Qt.LeftButton)) return;
                                                        const gp = mapToItem(focusScope, m.x, m.y);
                                                        if (!movedPastThreshold && (Math.abs(gp.x - pressGx) > 10 || Math.abs(gp.y - pressGy) > 10)) {
                                                            movedPastThreshold = true;
                                                            root.dragging = true;
                                                            root.dragClient = winSlot.modelData;
                                                        }
                                                        if (movedPastThreshold) {
                                                            root.dragX = gp.x;
                                                            root.dragY = gp.y;
                                                            root.dragHoverWsId = ovWin.computeDropTargetWs(gp.x, gp.y);
                                                        }
                                                    }
                                                    onReleased: (m) => {
                                                        if (m.button !== Qt.LeftButton) return;
                                                        if (movedPastThreshold && root.dragging) {
                                                            const targetWs = root.dragHoverWsId === 0
                                                                ? root.nextNewWorkspaceId
                                                                : root.dragHoverWsId;
                                                            const dragged = root.dragClient;
                                                            root.cancelDrag();
                                                            if (targetWs > 0 && targetWs !== Number(dragged.wsId)) {
                                                                root.moveWindowToWorkspace(dragged, targetWs);
                                                            }
                                                            return;
                                                        }
                                                        if (!wsPanel.isActive) {
                                                            root.selectWorkspaceIndex(wsPanel.index);
                                                            return;
                                                        }
                                                        Hyprland.dispatch("hl.dsp.focus({ window = 'address:" + winSlot.modelData.address + "' })");
                                                        root.doClose();
                                                    }
                                                    onCanceled: root.cancelDrag()
                                                }

                                                // Minimal floating hover-only close button (top-right)
                                                Rectangle {
                                                    anchors.top: parent.top
                                                    anchors.right: parent.right
                                                    anchors.margins: 10
                                                    width: 28; height: 28
                                                    radius: Theme.radiusPill
                                                    color: winClsM.containsMouse ? Theme.error : Theme.alpha(Theme.surfaceContainerHigh, 0.90)
                                                    opacity: winSlot.hovered && !root.dragging ? 1.0 : 0.0
                                                    scale: winSlot.hovered && !root.dragging ? 1.0 : 0.85
                                                    Behavior on opacity { NumberAnimation { duration: Theme.motionFastEffectsDuration } }
                                                    Behavior on scale { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionFastOvershoot } }

                                                    BaseIcon {
                                                        anchors.centerIn: parent
                                                        icon: "x"
                                                        size: Theme.sf(14)
                                                        color: winClsM.containsMouse ? Theme.on_error : Theme.foreground
                                                    }

                                                    MouseArea {
                                                        id: winClsM
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: Hyprland.dispatch("hl.dsp.window.close({ window = 'address:" + winSlot.modelData.address + "' })")
                                                    }
                                                }

                                                // Subtle hover-only floating caption pill (bottom-center)
                                                Rectangle {
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    anchors.bottom: parent.bottom
                                                    anchors.bottomMargin: 10
                                                    width: Math.min(parent.width - 28, hoverCapRow.implicitWidth + 20)
                                                    height: 26
                                                    radius: Theme.radiusPill
                                                    color: Theme.alpha(Theme.surfaceContainerHigh, 0.92)
                                                    opacity: winSlot.hovered && !root.dragging ? 1.0 : 0.0
                                                    Behavior on opacity { NumberAnimation { duration: Theme.motionFastEffectsDuration } }

                                                    RowLayout {
                                                        id: hoverCapRow
                                                        anchors.centerIn: parent
                                                        width: Math.min(parent.width - 16, implicitWidth)
                                                        spacing: 6

                                                        AppIcon {
                                                            visible: status === Image.Ready && winSlot.appIcon.length > 0
                                                            Layout.preferredWidth: 16; Layout.preferredHeight: 16
                                                            size: 16
                                                            source: winSlot.appIcon
                                                        }

                                                        Text {
                                                            Layout.fillWidth: true
                                                            text: String(winSlot.modelData.title || winSlot.modelData.className || "Window")
                                                            elide: Text.ElideRight
                                                            color: Theme.foreground
                                                            font.family: Theme.fontFamily
                                                            font.pixelSize: Theme.sf(10)
                                                            font.weight: Font.Medium
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                // ---- Popout menu under desktop pill ----
                                Rectangle {
                                    visible: wsPanel.menuOpen && wsPanel.isActive
                                    x: 18
                                    y: 50
                                    width: 188
                                    height: menuCol.implicitHeight + 12
                                    z: 20
                                    radius: Theme.cardRadius
                                    color: Theme.surfaceContainerHigh
                                    border.width: 1
                                    border.color: Theme.outline

                                    ColumnLayout {
                                        id: menuCol
                                        anchors.fill: parent
                                        anchors.margins: 6
                                        spacing: 2

                                        BaseMenuItem {
                                            Layout.fillWidth: true
                                            icon: "external-link"
                                            label: "Switch to " + wsPanel.modelData.label
                                            onClicked: {
                                                wsPanel.menuOpen = false;
                                                root.focusWorkspace(wsPanel.modelData.id);
                                            }
                                        }
                                        BaseMenuItem {
                                            Layout.fillWidth: true
                                            enabled: wsPanel.winCount > 0
                                            danger: true
                                            icon: "x"
                                            label: "Close all windows"
                                            onClicked: {
                                                wsPanel.menuOpen = false;
                                                root.requestCloseAllInWorkspace(wsPanel.modelData.id, wsPanel.winCount);
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // ---- "+" Add / Drop-to-New-Desktop tile on far right ----
                        Rectangle {
                            id: addWsBtn
                            readonly property bool isDropAdd: root.dragging && root.dragHoverWsId === 0
                            x: root.workspaceModels.length * (ovWin.wsCardW + ovWin.cardSpacing) + 12
                            y: Math.round((ovWin.wsCardH - height) / 2)
                            width: isDropAdd ? 116 : 96
                            height: isDropAdd ? 92 : 76
                            radius: Theme.cardRadius
                            color: isDropAdd
                                ? Theme.primaryContainer
                                : (addWsM.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh)
                            border.width: isDropAdd ? 2 : 1
                            border.color: isDropAdd ? Theme.primary : Theme.outline
                            scale: isDropAdd ? 1.06 : 1.0

                            Behavior on scale {
                                enabled: !Config.reducedMotion
                                SpringAnimation {
                                    spring: 4.4
                                    damping: 0.36
                                    epsilon: 0.002
                                }
                            }
                            Behavior on width {
                                enabled: !Config.reducedMotion
                                SpringAnimation { spring: 4.2; damping: 0.40; epsilon: 0.5 }
                            }
                            Behavior on height {
                                enabled: !Config.reducedMotion
                                SpringAnimation { spring: 4.2; damping: 0.40; epsilon: 0.5 }
                            }

                            Column {
                                anchors.centerIn: parent
                                spacing: 4

                                BaseIcon {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    icon: "plus"
                                    size: Theme.sf(22)
                                    color: addWsBtn.isDropAdd ? Theme.on_primary_container : Theme.foreground
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: addWsBtn.isDropAdd ? ("New WS " + root.nextNewWorkspaceId) : "New Desktop"
                                    color: addWsBtn.isDropAdd ? Theme.on_primary_container : Theme.on_surface_variant
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(9)
                                    font.weight: Font.DemiBold
                                }
                            }

                            MouseArea {
                                id: addWsM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.createAndSelectWorkspace()
                            }
                        }
                    }
                }

                // ---- Floating Drag Ghost while moving a window across desktops ----
                Rectangle {
                    visible: root.dragging && root.dragClient !== null
                    x: Math.round(root.dragX - width / 2)
                    y: Math.round(root.dragY - 22)
                    width: 232
                    height: 68
                    z: 100
                    radius: Theme.cardRadius
                    color: Theme.surfaceContainerHigh
                    border.width: 1
                    border.color: Theme.outline

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 10

                        BaseIcon {
                            icon: "grip-vertical"
                            size: Theme.sf(18)
                            color: Theme.foreground
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Text {
                                Layout.fillWidth: true
                                text: root.dragClient ? String(root.dragClient.title || root.dragClient.className || "Window") : ""
                                elide: Text.ElideRight
                                color: Theme.foreground
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.weight: Font.Medium
                            }
                            Text {
                                text: root.dragHoverWsId === 0
                                    ? ("Move to New Desktop " + root.nextNewWorkspaceId)
                                    : (root.dragHoverWsId > 0 ? ("Move to Desktop " + root.dragHoverWsId) : "Drop onto a desktop")
                                color: Theme.on_surface_variant
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(10)
                            }
                        }
                    }
                }

                // ---- Confirm Close All Windows ----
                BaseDialog {
                    open: root.pendingCloseAllWsId > 0
                    icon: "x"
                    title: "Close all windows in Desktop " + root.pendingCloseAllWsId + "?"
                    supportingText: "This will close " + root.pendingCloseAllCount + (root.pendingCloseAllCount === 1 ? " open window" : " open windows") + " on Desktop " + root.pendingCloseAllWsId + "."
                    confirmLabel: "Close all"
                    cancelLabel: "Cancel"
                    confirmDanger: true
                    onAccepted: root.confirmCloseAllInWorkspace()
                    onRejected: root.pendingCloseAllWsId = -1
                }
            }
        }
    }
}
