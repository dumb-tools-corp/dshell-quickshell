import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Reusable Display & Monitor Manager panel: interactive drag-and-snap arrangement canvas,
// multi-monitor presets (2, 3+ displays), resolution/Hz, scale, rotation, VRR, HDR / 10-bit,
// and internal/DDC brightness.
ColumnLayout {
    id: root

    property bool showBack: false
    property bool active: false
    signal backClicked()

    property var draftPositions: ({})
    property bool layoutDirty: false
    property string draggingMonitor: ""
    property string selectedMonitorName: ""

    readonly property var scaleChoices: [1.0, 1.2, 1.25, 1.5, 2.0]
    readonly property var rotationChoices: [
        { val: 0, label: "0°" },
        { val: 1, label: "90°" },
        { val: 2, label: "180°" },
        { val: 3, label: "270°" }
    ]
    readonly property var vrrChoices: [
        { val: 0, label: "Off" },
        { val: 1, label: "On" },
        { val: 2, label: "Fullscreen" }
    ]
    readonly property var bitdepthChoices: [
        { val: 8,  label: "8-bit" },
        { val: 10, label: "10-bit" }
    ]
    readonly property var cmChoices: [
        { val: "auto", label: "Auto" },
        { val: "wide", label: "Wide" },
        { val: "hdr",  label: "HDR" }
    ]

    spacing: 12

    function syncDraftFromDisplay() {
        const list = Display.monitors || [];
        const map = ({});
        for (let i = 0; i < list.length; i++) {
            const m = list[i];
            if (!m || !m.name) continue;
            map[m.name] = { x: Math.round(Number(m.x) || 0), y: Math.round(Number(m.y) || 0) };
        }
        root.draftPositions = map;
        root.layoutDirty = false;
        if (list.length > 0 && !Display.findMonitor(root.selectedMonitorName)) {
            root.selectedMonitorName = (Display.externalMonitor ? Display.externalMonitor.name : list[0].name);
        }
    }

    function draftPosFor(mon) {
        if (!mon || !mon.name) return { x: 0, y: 0 };
        const p = root.draftPositions && root.draftPositions[mon.name];
        if (p) return { x: Number(p.x) || 0, y: Number(p.y) || 0 };
        return { x: Math.round(Number(mon.x) || 0), y: Math.round(Number(mon.y) || 0) };
    }

    function rectsOverlap(ax, ay, aw, ah, bx, by, bw, bh) {
        return ax < bx + bw && ax + aw > bx && ay < by + bh && ay + ah > by;
    }

    function overlapsAnyOther(monName, x, y, w, h) {
        const list = Display.monitors || [];
        for (let i = 0; i < list.length; i++) {
            const o = list[i];
            if (!o || o.disabled || o.name === monName) continue;
            const op = draftPosFor(o);
            const osz = Display.logicalSize(o);
            if (rectsOverlap(x, y, w, h, op.x, op.y, osz.width, osz.height)) return true;
        }
        return false;
    }

    function resolveNonOverlappingPos(monName, candX, candY) {
        const mon = Display.findMonitor(monName);
        if (!mon) return { x: Math.round(candX), y: Math.round(candY) };
        const sz = Display.logicalSize(mon);
        let x = Math.round(candX);
        let y = Math.round(candY);
        const list = Display.monitors || [];

        for (let pass = 0; pass < 4; pass++) {
            let collided = false;
            for (let i = 0; i < list.length; i++) {
                const o = list[i];
                if (!o || o.disabled || o.name === monName) continue;
                const op = draftPosFor(o);
                const osz = Display.logicalSize(o);
                if (!rectsOverlap(x, y, sz.width, sz.height, op.x, op.y, osz.width, osz.height)) continue;
                collided = true;
                const pushes = [
                    { x: op.x - sz.width, y: y },
                    { x: op.x + osz.width, y: y },
                    { x: x, y: op.y - sz.height },
                    { x: x, y: op.y + osz.height }
                ];
                let best = null;
                let bestDist = Infinity;
                for (let k = 0; k < pushes.length; k++) {
                    const p = pushes[k];
                    const d = Math.hypot(p.x - candX, p.y - candY);
                    const free = !overlapsAnyOther(monName, p.x, p.y, sz.width, sz.height);
                    const score = free ? d : (d + 1e6);
                    if (score < bestDist) {
                        bestDist = score;
                        best = p;
                    }
                }
                if (best) {
                    x = Math.round(best.x);
                    y = Math.round(best.y);
                }
            }
            if (!collided) break;
        }

        if (overlapsAnyOther(monName, x, y, sz.width, sz.height)) {
            return draftPosFor(mon);
        }
        return { x: x, y: y };
    }

    function computeSnappedPos(monName, rawX, rawY, snapThreshold) {
        const mon = Display.findMonitor(monName);
        if (!mon) return { x: Math.round(rawX), y: Math.round(rawY) };
        const sz = Display.logicalSize(mon);
        let sx = Math.round(rawX);
        let sy = Math.round(rawY);
        let bestDx = snapThreshold + 1;
        let bestDy = snapThreshold + 1;

        const list = Display.monitors || [];
        for (let i = 0; i < list.length; i++) {
            const o = list[i];
            if (!o || o.disabled || o.name === monName) continue;
            const op = draftPosFor(o);
            const osz = Display.logicalSize(o);

            // Candidate X alignments: right-to-left, left-to-right, left-to-left, right-to-right
            const xCands = [
                op.x + osz.width,
                op.x - sz.width,
                op.x,
                op.x + osz.width - sz.width
            ];
            for (let k = 0; k < xCands.length; k++) {
                const d = Math.abs(rawX - xCands[k]);
                if (d < bestDx) {
                    bestDx = d;
                    sx = Math.round(xCands[k]);
                }
            }

            // Candidate Y alignments: bottom-to-top, top-to-bottom, top-to-top, bottom-to-bottom
            const yCands = [
                op.y + osz.height,
                op.y - sz.height,
                op.y,
                op.y + osz.height - sz.height
            ];
            for (let k = 0; k < yCands.length; k++) {
                const d = Math.abs(rawY - yCands[k]);
                if (d < bestDy) {
                    bestDy = d;
                    sy = Math.round(yCands[k]);
                }
            }
        }
        return resolveNonOverlappingPos(monName, sx, sy);
    }

    function applyDraftLayout() {
        const list = Display.monitors || [];
        const activeMons = [];
        for (let i = 0; i < list.length; i++) {
            if (list[i] && !list[i].disabled) activeMons.push(list[i]);
        }
        if (activeMons.length === 0) return;

        let minX = 1e9, minY = 1e9;
        for (let i = 0; i < activeMons.length; i++) {
            const p = draftPosFor(activeMons[i]);
            if (p.x < minX) minX = p.x;
            if (p.y < minY) minY = p.y;
        }
        if (!isFinite(minX)) minX = 0;
        if (!isFinite(minY)) minY = 0;

        const norm = Object.assign({}, root.draftPositions || ({}));
        for (let i = 0; i < activeMons.length; i++) {
            const m = activeMons[i];
            const p = draftPosFor(m);
            const nx = Math.round(p.x - minX);
            const ny = Math.round(p.y - minY);
            norm[m.name] = { x: nx, y: ny };
            Display.setMonitorPosition(m.name, nx, ny);
        }
        root.draftPositions = norm;
        root.layoutDirty = false;
    }

    Connections {
        target: Display
        function onMonitorsChanged() {
            if (!root.draggingMonitor) root.syncDraftFromDisplay();
        }
    }

    onActiveChanged: {
        if (active) {
            Display.refresh();
            Display.refreshDdc();
            Brightness.refresh();
            root.syncDraftFromDisplay();
        }
    }

    Component.onCompleted: {
        root.syncDraftFromDisplay();
        if (active) {
            Display.refresh();
            Display.refreshDdc();
            Brightness.refresh();
        }
    }

    PanelHeader {
        showBack: root.showBack
        glyph: "󰍹"
        title: "Displays"
        onBackClicked: root.backClicked()

        IconButton {
            glyph: "󰆓"
            accessibleName: "Save display layout"
            onClicked: Display.saveLayout()
        }

        IconButton {
            glyph: "󰑐"
            accessibleName: "Refresh displays"
            active: Display.busy
            onClicked: {
                Display.refresh();
                Display.refreshDdc();
            }
        }
    }

    Divider {}

    // ---- 15-Second Revert Confirmation Banner ----
    Rectangle {
        visible: !!Display.pendingRevert
        Layout.fillWidth: true
        implicitHeight: revertBannerCol.implicitHeight + 16
        radius: Config.cornerRadius
        color: Theme.alpha(Theme.warning, 0.16)
        border.width: 1
        border.color: Theme.warning

        ColumnLayout {
            id: revertBannerCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 8
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: "󰀦"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeLarge
                    color: Theme.warning
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        Layout.fillWidth: true
                        text: "Keep display changes?"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.bold: true
                        color: Theme.foreground
                    }

                    Text {
                        Layout.fillWidth: true
                        text: "Reverting in " + Math.max(0, Number(Display.revertSecondsLeft) || 0) + "s"
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                        color: Theme.on_surface_variant
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 26
                    radius: Config.cornerRadius
                    Accessible.role: Accessible.Button
                    Accessible.name: "Keep display changes"
                    color: keepDispM.containsMouse ? Qt.lighter(Theme.primary, 1.08) : Theme.primary
                    border.width: 1
                    border.color: Theme.primary

                    Text {
                        anchors.centerIn: parent
                        text: "Keep"
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                        font.bold: true
                        color: Theme.on_primary
                    }

                    MouseArea {
                        id: keepDispM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (typeof Display.confirmPendingLayout === "function") Display.confirmPendingLayout()
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 26
                    radius: Config.cornerRadius
                    Accessible.role: Accessible.Button
                    Accessible.name: "Revert display changes"
                    color: revertDispM.containsMouse ? Theme.error : Theme.surface
                    border.width: 1
                    border.color: revertDispM.containsMouse ? Theme.error : Theme.outline_variant

                    Text {
                        anchors.centerIn: parent
                        text: "Revert"
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                        font.bold: true
                        color: revertDispM.containsMouse ? Theme.on_error : Theme.foreground
                    }

                    MouseArea {
                        id: revertDispM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (typeof Display.revertPendingLayout === "function") Display.revertPendingLayout()
                    }
                }
            }
        }
    }

    // ---- Interactive Monitor Arrangement Canvas (visible when >=1 monitor is connected) ----
    ColumnLayout {
        visible: Display.count >= 1
        Layout.fillWidth: true
        spacing: 6

        SectionLabel {
            title: "ARRANGEMENT"
            detail: Display.count >= 2
                    ? (root.layoutDirty ? "Unsaved changes" : "Drag to arrange")
                    : (Display.monitors.length > 0 ? Display.monitors[0].name : "")
        }

        Rectangle {
            id: arrangementCanvas
            Layout.fillWidth: true
            implicitHeight: Display.count >= 2 ? 168 : 112
            radius: Config.cornerRadius
            color: Theme.background
            border.width: 1
            border.color: root.layoutDirty ? Theme.primary : Theme.outline_variant
            clip: true

            // Compute bounding box & scale factor to fit all monitors comfortably
            readonly property var layoutMetrics: {
                const list = Display.monitors || [];
                // Depend on draftPositions so canvas re-centers when positions update
                const dp = root.draftPositions;
                let minX = 1e9, minY = 1e9, maxX = -1e9, maxY = -1e9;
                for (let i = 0; i < list.length; i++) {
                    const m = list[i];
                    if (!m) continue;
                    const p = (dp && dp[m.name]) ? dp[m.name] : { x: Number(m.x) || 0, y: Number(m.y) || 0 };
                    const sz = Display.logicalSize(m);
                    if (p.x < minX) minX = p.x;
                    if (p.y < minY) minY = p.y;
                    if (p.x + sz.width > maxX) maxX = p.x + sz.width;
                    if (p.y + sz.height > maxY) maxY = p.y + sz.height;
                }
                if (!isFinite(minX)) { minX = 0; minY = 0; maxX = 1920; maxY = 1080; }
                const spanW = Math.max(800, maxX - minX);
                const spanH = Math.max(500, maxY - minY);
                const pad = 22;
                const availW = Math.max(120, arrangementCanvas.width - pad * 2);
                const availH = Math.max(60, arrangementCanvas.height - pad * 2);
                // Leave room around multi-monitor bounds so dragging feels natural
                const scaleFactor = Math.min(availW / (spanW * (Display.count >= 2 ? 1.18 : 1.0)), availH / (spanH * (Display.count >= 2 ? 1.18 : 1.0)));
                const clampedScale = Math.max(0.02, Math.min(0.14, scaleFactor));
                const centerWorldX = (minX + maxX) * 0.5;
                const centerWorldY = (minY + maxY) * 0.5;
                return {
                    scale: clampedScale,
                    offsetX: arrangementCanvas.width * 0.5 - centerWorldX * clampedScale,
                    offsetY: arrangementCanvas.height * 0.5 - centerWorldY * clampedScale
                };
            }

            // Subtle alignment grid dots
            Canvas {
                id: gridDotsCanvas
                anchors.fill: parent
                opacity: 0.25
                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()
                onPaint: {
                    const ctx = getContext("2d");
                    ctx.clearRect(0, 0, width, height);
                    ctx.fillStyle = Theme.outline;
                    const step = 16;
                    for (let y = step; y < height; y += step) {
                        for (let x = step; x < width; x += step) {
                            ctx.fillRect(x, y, 1, 1);
                        }
                    }
                }
            }

            Connections {
                target: Theme
                function onOutlineChanged() { gridDotsCanvas.requestPaint(); }
                function onIsDarkChanged() { gridDotsCanvas.requestPaint(); }
            }

            Repeater {
                model: Display.monitors
                delegate: Rectangle {
                    id: monTile
                    required property var modelData
                    readonly property var sz: Display.logicalSize(modelData)
                    readonly property var pos: root.draftPosFor(modelData)
                    readonly property real sc: arrangementCanvas.layoutMetrics.scale
                    readonly property bool isDragging: root.draggingMonitor === modelData.name
                    readonly property bool isSelected: root.selectedMonitorName === modelData.name
                    readonly property bool canDrag: Display.count >= 2 && !modelData.disabled

                    property real dragStartMouseX: 0
                    property real dragStartMouseY: 0
                    property real dragStartWorldX: 0
                    property real dragStartWorldY: 0
                    property real frozenScale: 0.06

                    x: Math.round(arrangementCanvas.layoutMetrics.offsetX + pos.x * sc)
                    y: Math.round(arrangementCanvas.layoutMetrics.offsetY + pos.y * sc)
                    width: Math.max(66, Math.round(sz.width * sc))
                    height: Math.max(44, Math.round(sz.height * sc))
                    z: isDragging ? 20 : (isSelected ? 10 : 1)
                    radius: Config.cornerRadius
                    color: modelData.disabled
                           ? Theme.alpha(Theme.surface, 0.45)
                           : (isDragging
                              ? Theme.alpha(Theme.primary, 0.32)
                              : (isSelected ? Theme.alpha(Theme.primary, 0.20) : Theme.surface_variant))
                    border.width: (isDragging || isSelected || modelData.focused) ? 2 : 1
                    border.color: modelData.disabled
                                  ? Theme.outline_variant
                                  : ((isDragging || isSelected) ? Theme.primary : (modelData.focused ? Theme.alpha(Theme.primary, 0.7) : Theme.outline))

                    Column {
                        anchors.centerIn: parent
                        width: parent.width - 8
                        spacing: 1

                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            text: monTile.modelData.name
                            font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10); font.bold: true
                            color: monTile.modelData.disabled ? Theme.outline : Theme.foreground
                        }

                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            text: monTile.modelData.disabled
                                  ? "Disabled"
                                  : (monTile.modelData.width + "×" + monTile.modelData.height)
                            font.family: Theme.fontFamily; font.pixelSize: Theme.sf(8)
                            color: Theme.on_surface_variant
                        }

                        Text {
                            visible: monTile.height >= 54 && !monTile.modelData.disabled
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            text: Math.round(monTile.pos.x) + "," + Math.round(monTile.pos.y)
                            font.family: Theme.fontFamily; font.pixelSize: Theme.sf(8)
                            color: Theme.outline
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: monTile.canDrag
                                     ? (monTile.isDragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor)
                                     : Qt.ArrowCursor
                        onPressed: (mouse) => {
                            root.selectedMonitorName = monTile.modelData.name;
                            if (!monTile.canDrag) return;
                            const pt = mapToItem(arrangementCanvas, mouse.x, mouse.y);
                            monTile.dragStartMouseX = pt.x;
                            monTile.dragStartMouseY = pt.y;
                            monTile.dragStartWorldX = monTile.pos.x;
                            monTile.dragStartWorldY = monTile.pos.y;
                            monTile.frozenScale = Math.max(0.02, arrangementCanvas.layoutMetrics.scale);
                            root.draggingMonitor = monTile.modelData.name;
                        }
                        onPositionChanged: (mouse) => {
                            if (!monTile.isDragging) return;
                            const pt = mapToItem(arrangementCanvas, mouse.x, mouse.y);
                            const dx = (pt.x - monTile.dragStartMouseX) / monTile.frozenScale;
                            const dy = (pt.y - monTile.dragStartMouseY) / monTile.frozenScale;
                            const snapThreshold = Math.round(14 / monTile.frozenScale);
                            const snapped = root.computeSnappedPos(
                                monTile.modelData.name,
                                monTile.dragStartWorldX + dx,
                                monTile.dragStartWorldY + dy,
                                snapThreshold
                            );
                            const next = Object.assign({}, root.draftPositions || ({}));
                            next[monTile.modelData.name] = snapped;
                            root.draftPositions = next;
                            root.layoutDirty = true;
                        }
                        onReleased: {
                            if (monTile.isDragging) root.draggingMonitor = "";
                        }
                        onCanceled: {
                            if (monTile.isDragging) root.draggingMonitor = "";
                        }
                    }
                }
            }
        }

        // Apply / Discard bar shown when user drags displays to a new arrangement
        RowLayout {
            visible: Display.count >= 2 && root.layoutDirty
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 28
                radius: Config.cornerRadius
                color: applyArrM.containsMouse ? Qt.lighter(Theme.primary, 1.08) : Theme.primary
                border.width: 1
                border.color: Theme.primary

                Text {
                    anchors.centerIn: parent
                    text: "󰄬  Apply Layout"
                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10); font.bold: true
                    color: Theme.on_primary
                }

                MouseArea {
                    id: applyArrM
                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: root.applyDraftLayout()
                }
            }

            Rectangle {
                Layout.preferredWidth: 74
                implicitHeight: 28
                radius: Config.cornerRadius
                color: discArrM.containsMouse ? Theme.surface_variant : "transparent"
                border.width: 1
                border.color: Theme.outline_variant

                Text {
                    anchors.centerIn: parent
                    text: "Discard"
                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10); font.bold: true
                    color: Theme.on_surface_variant
                }

                MouseArea {
                    id: discArrM
                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: root.syncDraftFromDisplay()
                }
            }
        }
    }

    // ---- Multi-Monitor Layout Presets (shown when 2+ monitors are connected) ----
    ColumnLayout {
        visible: Display.count >= 2
        Layout.fillWidth: true
        spacing: 6

        SectionLabel {
            title: "LAYOUT PRESET"
            detail: Display.count + " connected"
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Repeater {
                model: [
                    { id: "extend",   glyph: "󰍺", label: "Extend" },
                    { id: "mirror",   glyph: "󰍹", label: "Mirror" },
                    { id: "external", glyph: "󰔂", label: "External" },
                    { id: "internal", glyph: "󰌢", label: "Built-in" }
                ]
                delegate: Rectangle {
                    id: presetBtn
                    required property var modelData
                    readonly property bool isCur: Display.activePreset === modelData.id

                    Layout.fillWidth: true
                    implicitHeight: 42
                    radius: Config.cornerRadius
                    color: isCur ? Theme.primary : (prMouse.containsMouse ? Theme.surface_variant : "transparent")
                    border.width: 1
                    border.color: isCur ? Theme.primary : Theme.outline_variant

                    Column {
                        anchors.centerIn: parent
                        spacing: 2
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: presetBtn.modelData.glyph
                            font.family: Theme.fontFamily; font.pixelSize: Theme.fontSize
                            color: presetBtn.isCur ? Theme.on_primary : Theme.foreground
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: presetBtn.modelData.label
                            font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9); font.bold: presetBtn.isCur
                            color: presetBtn.isCur ? Theme.on_primary : Theme.on_surface_variant
                        }
                    }

                    MouseArea {
                        id: prMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Display.setPreset(presetBtn.modelData.id)
                    }
                }
            }
        }

        // Quick Relative Placement (supports 2, 3+ displays using selected display vs anchor)
        RowLayout {
            id: placeRow
            visible: Display.activePreset === "extend"
            Layout.fillWidth: true
            spacing: 4

            readonly property string targetName: {
                if (Display.count > 2 && root.selectedMonitorName.length > 0) return root.selectedMonitorName;
                return Display.externalMonitor ? Display.externalMonitor.name : "";
            }
            readonly property string anchorName: {
                const intr = Display.internalMonitor;
                if (intr && intr.name !== targetName) return intr.name;
                for (let i = 0; i < Display.monitors.length; i++) {
                    if (Display.monitors[i].name !== targetName && !Display.monitors[i].disabled)
                        return Display.monitors[i].name;
                }
                return "";
            }

            Text {
                text: placeRow.targetName ? (placeRow.targetName.toUpperCase() + ":") : "PLACE:"
                font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9); font.bold: true
                color: Theme.on_surface_variant
            }

            Repeater {
                model: [
                    { id: "left",  label: "Left" },
                    { id: "right", label: "Right" },
                    { id: "above", label: "Above" },
                    { id: "below", label: "Below" }
                ]
                delegate: Rectangle {
                    id: plChip
                    required property var modelData
                    readonly property bool sel: Display.count === 2 && Display.activePlacement === modelData.id
                    Layout.fillWidth: true
                    implicitHeight: 24
                    radius: Config.cornerRadius
                    color: sel ? Theme.primary : (plM.containsMouse ? Theme.surface_variant : "transparent")
                    border.width: 1
                    border.color: sel ? Theme.primary : Theme.outline_variant
                    Text {
                        anchors.centerIn: parent
                        text: plChip.modelData.label
                        font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10); font.bold: plChip.sel
                        color: plChip.sel ? Theme.on_primary : Theme.foreground
                    }
                    MouseArea {
                        id: plM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (placeRow.targetName && placeRow.anchorName) {
                                Display.placeMonitor(placeRow.targetName, plChip.modelData.id, placeRow.anchorName);
                            } else {
                                Display.setRelativePlacement(plChip.modelData.id);
                            }
                        }
                    }
                }
            }
        }
    }

    EmptyState {
        visible: Display.monitors.length === 0
        glyph: "󰍹"
        title: "No displays detected"
        subtitle: "Click refresh to query Hyprland monitors"
    }

    // ---- Per-Monitor Cards ----
    Repeater {
        model: Display.monitors
        delegate: Rectangle {
            id: monCard
            required property var modelData
            readonly property bool isInt: Display.isInternal(modelData)
            readonly property var ddcInfo: Display.ddcMap[modelData.name] || null
            readonly property string curModeStr: modelData.width + "x" + modelData.height + "@" + Number(modelData.refreshRate).toFixed(2) + "Hz"
            readonly property string curCmNorm: {
                const raw = String(modelData.colorManagementPreset || "auto").toLowerCase();
                if (raw === "hdr" || raw === "hdredid") return "hdr";
                if (raw === "wide") return "wide";
                return "auto";
            }
            property bool modesExpanded: false

            Layout.fillWidth: true
            implicitHeight: cardCol.implicitHeight + 20
            radius: Config.cornerRadius
            color: Theme.surface_variant
            border.width: 1
            border.color: modelData.focused ? Theme.alpha(Theme.primary, 0.55) : Theme.outline_variant

            ColumnLayout {
                id: cardCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 10
                spacing: 8

                // Monitor header
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: monCard.isInt ? "󰌢" : "󰍹"
                        font.family: Theme.fontFamily; font.pixelSize: Theme.sf(16)
                        color: monCard.modelData.disabled ? Theme.outline : Theme.primary
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        Text {
                            Layout.fillWidth: true
                            text: monCard.modelData.name + (monCard.isInt ? "  (Built-in)" : "")
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
                            color: monCard.modelData.disabled ? Theme.on_surface_variant : Theme.foreground
                        }
                        Text {
                            Layout.fillWidth: true
                            text: monCard.modelData.disabled
                                  ? "Disabled"
                                  : (Display.formatMode(monCard.modelData) + "  ·  "
                                     + Number(monCard.modelData.scale || 1).toFixed(2).replace(/\.?0+$/, "") + "×"
                                     + (Number(monCard.modelData.bitdepth) === 10 ? "  ·  10-bit" : "")
                                     + (monCard.curCmNorm === "hdr" ? " HDR" : "")
                                     + (monCard.modelData.mirrorOf !== "none" ? ("  ·  Mirror of " + monCard.modelData.mirrorOf) : ""))
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10)
                            color: Theme.on_surface_variant
                        }
                    }

                    ToggleSwitch {
                        visible: Display.count >= 2
                        checked: !monCard.modelData.disabled
                        interactive: monCard.modelData.disabled || Display.enabledCount > 1
                        onToggled: Display.applyMonitor(monCard.modelData, { disabled: !monCard.modelData.disabled })
                    }
                }

                // Scale selector
                ColumnLayout {
                    visible: !monCard.modelData.disabled
                    Layout.fillWidth: true
                    spacing: 4

                    Text {
                        text: "SCALE"
                        font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9); font.bold: true; font.letterSpacing: 0.6
                        color: Theme.on_surface_variant
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Repeater {
                            model: root.scaleChoices
                            delegate: Rectangle {
                                id: scChip
                                required property real modelData
                                readonly property bool active: Math.abs(Number(monCard.modelData.scale || 1) - modelData) < 0.03

                                Layout.fillWidth: true
                                implicitHeight: 24
                                radius: Config.cornerRadius
                                color: active ? Theme.primary : (scM.containsMouse ? Theme.surface : "transparent")
                                border.width: 1
                                border.color: active ? Theme.primary : Theme.outline_variant

                                Text {
                                    anchors.centerIn: parent
                                    text: scChip.modelData + "×"
                                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10); font.bold: scChip.active
                                    color: scChip.active ? Theme.on_primary : Theme.foreground
                                }

                                MouseArea {
                                    id: scM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Display.applyMonitor(monCard.modelData, { scale: scChip.modelData })
                                }
                            }
                        }
                    }
                }

                // Rotation selector
                ColumnLayout {
                    visible: !monCard.modelData.disabled
                    Layout.fillWidth: true
                    spacing: 4

                    Text {
                        text: "ROTATION"
                        font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9); font.bold: true; font.letterSpacing: 0.6
                        color: Theme.on_surface_variant
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Repeater {
                            model: root.rotationChoices
                            delegate: Rectangle {
                                id: rotChip
                                required property var modelData
                                readonly property bool active: Number(monCard.modelData.transform || 0) === modelData.val

                                Layout.fillWidth: true
                                implicitHeight: 24
                                radius: Config.cornerRadius
                                color: active ? Theme.primary : (rM.containsMouse ? Theme.surface : "transparent")
                                border.width: 1
                                border.color: active ? Theme.primary : Theme.outline_variant

                                Text {
                                    anchors.centerIn: parent
                                    text: rotChip.modelData.label
                                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10); font.bold: rotChip.active
                                    color: rotChip.active ? Theme.on_primary : Theme.foreground
                                }

                                MouseArea {
                                    id: rM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Display.applyMonitor(monCard.modelData, { transform: rotChip.modelData.val })
                                }
                            }
                        }
                    }
                }

                // Resolution & refresh rate selector (collapsible when many modes exist)
                ColumnLayout {
                    visible: !monCard.modelData.disabled && monCard.modelData.availableModes.length > 1
                    Layout.fillWidth: true
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            Layout.fillWidth: true
                            text: "RESOLUTION & REFRESH"
                            font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9); font.bold: true; font.letterSpacing: 0.6
                            color: Theme.on_surface_variant
                        }
                        Text {
                            visible: monCard.modelData.availableModes.length > 4
                            text: monCard.modesExpanded ? "Hide" : ("All (" + monCard.modelData.availableModes.length + ")")
                            font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9); font.bold: true
                            color: Theme.primary
                            MouseArea {
                                anchors.fill: parent; anchors.margins: -4
                                cursorShape: Qt.PointingHandCursor
                                onClicked: monCard.modesExpanded = !monCard.modesExpanded
                            }
                        }
                    }

                    Flow {
                        Layout.fillWidth: true
                        spacing: 4

                        Repeater {
                            model: monCard.modesExpanded
                                   ? monCard.modelData.availableModes
                                   : monCard.modelData.availableModes.slice(0, 4)
                            delegate: Rectangle {
                                id: mChip
                                required property string modelData
                                readonly property bool active: mChip.modelData === monCard.curModeStr
                                    || mChip.modelData.indexOf(monCard.modelData.width + "x" + monCard.modelData.height + "@" + Math.round(monCard.modelData.refreshRate)) === 0

                                width: mLbl.implicitWidth + 14
                                height: 24
                                radius: Config.cornerRadius
                                color: active ? Theme.primary : (mM.containsMouse ? Theme.surface : "transparent")
                                border.width: 1
                                border.color: active ? Theme.primary : Theme.outline_variant

                                Text {
                                    id: mLbl
                                    anchors.centerIn: parent
                                    text: mChip.modelData.replace(/\.00Hz$/, "Hz")
                                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9); font.bold: mChip.active
                                    color: mChip.active ? Theme.on_primary : Theme.foreground
                                }

                                MouseArea {
                                    id: mM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Display.applyMonitor(monCard.modelData, { mode: mChip.modelData })
                                }
                            }
                        }
                    }
                }

                // Variable Refresh Rate (Adaptive Sync / VRR) selector
                ColumnLayout {
                    visible: !monCard.modelData.disabled
                    Layout.fillWidth: true
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            text: "ADAPTIVE SYNC (VRR)"
                            font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9); font.bold: true; font.letterSpacing: 0.6
                            color: Theme.on_surface_variant
                        }

                        Item { Layout.fillWidth: true }

                        Text {
                            readonly property int curVrr: typeof monCard.modelData.vrr === "number"
                                ? monCard.modelData.vrr
                                : (monCard.modelData.vrr ? 1 : 0)
                            readonly property bool live: !!monCard.modelData.vrrLive
                            readonly property bool cap: !!monCard.modelData.vrrCapable
                            text: {
                                if (!cap) return "Not supported";
                                if (live) return "Active";
                                if (curVrr === 2) return "Armed (fullscreen)";
                                if (curVrr === 1) return "Pending";
                                return "Off";
                            }
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(9)
                            font.bold: cap && (live || curVrr > 0)
                            color: {
                                if (!cap) return Theme.outline;
                                if (live) return Theme.success;
                                if (curVrr === 2) return Theme.primary;
                                return Theme.on_surface_variant;
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Repeater {
                            model: root.vrrChoices
                            delegate: Rectangle {
                                id: vrrChip
                                required property var modelData
                                readonly property bool cap: !!monCard.modelData.vrrCapable
                                readonly property bool allowed: cap || modelData.val === 0
                                readonly property int curVrr: typeof monCard.modelData.vrr === "number"
                                    ? monCard.modelData.vrr
                                    : (monCard.modelData.vrr ? 1 : 0)
                                readonly property bool active: curVrr === modelData.val

                                Layout.fillWidth: true
                                implicitHeight: 24
                                radius: Config.cornerRadius
                                opacity: allowed ? 1.0 : 0.42
                                color: active ? Theme.primary : (vrrM.containsMouse && allowed ? Theme.surface : "transparent")
                                border.width: 1
                                border.color: active ? Theme.primary : Theme.outline_variant

                                Text {
                                    anchors.centerIn: parent
                                    text: vrrChip.modelData.label
                                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10); font.bold: vrrChip.active
                                    color: vrrChip.active ? Theme.on_primary : Theme.foreground
                                }

                                MouseArea {
                                    id: vrrM
                                    anchors.fill: parent
                                    enabled: vrrChip.allowed
                                    hoverEnabled: vrrChip.allowed
                                    cursorShape: vrrChip.allowed ? Qt.PointingHandCursor : Qt.ForbiddenCursor
                                    onClicked: Display.setVrr(monCard.modelData.name, vrrChip.modelData.val)
                                }
                            }
                        }
                    }
                }

                // HDR & Color Depth (10-bit / HDR) selector alongside VRR
                ColumnLayout {
                    visible: !monCard.modelData.disabled
                    Layout.fillWidth: true
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            Layout.fillWidth: true
                            text: "COLOR & HDR"
                            font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9); font.bold: true; font.letterSpacing: 0.6
                            color: Theme.on_surface_variant
                        }
                        Text {
                            visible: !!monCard.modelData.hdrCapable
                            text: "HDR capable"
                            font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9)
                            color: Theme.primary
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Repeater {
                            model: root.bitdepthChoices
                            delegate: Rectangle {
                                id: bdChip
                                required property var modelData
                                readonly property bool active: Number(monCard.modelData.bitdepth || 8) === modelData.val

                                Layout.fillWidth: true
                                implicitHeight: 24
                                radius: Config.cornerRadius
                                color: active ? Theme.primary : (bdM.containsMouse ? Theme.surface : "transparent")
                                border.width: 1
                                border.color: active ? Theme.primary : Theme.outline_variant

                                Text {
                                    anchors.centerIn: parent
                                    text: bdChip.modelData.label
                                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10); font.bold: bdChip.active
                                    color: bdChip.active ? Theme.on_primary : Theme.foreground
                                }

                                MouseArea {
                                    id: bdM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Display.setBitdepth(monCard.modelData.name, bdChip.modelData.val)
                                }
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 1
                            Layout.preferredHeight: 16
                            color: Theme.outline_variant
                        }

                        Repeater {
                            model: root.cmChoices
                            delegate: Rectangle {
                                id: cmChip
                                required property var modelData
                                readonly property bool active: monCard.curCmNorm === modelData.val

                                Layout.fillWidth: true
                                implicitHeight: 24
                                radius: Config.cornerRadius
                                color: active ? Theme.primary : (cmM.containsMouse ? Theme.surface : "transparent")
                                border.width: 1
                                border.color: active ? Theme.primary : Theme.outline_variant

                                Text {
                                    anchors.centerIn: parent
                                    text: cmChip.modelData.label
                                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10); font.bold: cmChip.active
                                    color: cmChip.active ? Theme.on_primary : Theme.foreground
                                }

                                MouseArea {
                                    id: cmM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Display.setColorManagement(monCard.modelData.name, cmChip.modelData.val)
                                }
                            }
                        }
                    }
                }

                // Internal backlight brightness slider
                QsSlider {
                    visible: !monCard.modelData.disabled && monCard.isInt && Brightness.available
                    glyph: Brightness.percent <= 30 ? "󰃞" : (Brightness.percent <= 70 ? "󰃟" : "󰃠")
                    value: Brightness.percent / 100.0
                    onGlyphClicked: Brightness.set(Brightness.percent <= 25 ? 80 : 25)
                    onMoved: (v) => Brightness.set(Math.max(1, Math.round(v * 100)))
                }

                // External monitor DDC/CI brightness slider (when ddcutil detects this display)
                QsSlider {
                    visible: !monCard.modelData.disabled && !monCard.isInt && Display.ddcAvailable && monCard.ddcInfo !== null
                    glyph: "󰃠"
                    value: monCard.ddcInfo ? (monCard.ddcInfo.percent / 100.0) : 0.5
                    onGlyphClicked: { if (monCard.ddcInfo) Display.setExternalBrightness(monCard.ddcInfo.bus, monCard.ddcInfo.percent <= 25 ? 80 : 25); }
                    onMoved: (v) => { if (monCard.ddcInfo) Display.setExternalBrightness(monCard.ddcInfo.bus, Math.round(v * 100)); }
                }
            }
        }
    }

    // Shell UI Font Scale (alongside monitor scale settings)
    Divider {}

    RowLayout {
        Layout.fillWidth: true
        spacing: 4

        Text {
            Layout.fillWidth: true
            text: "UI Font Scale"
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.foreground
        }

        Repeater {
            model: [
                { val: 0.9, label: "90%" },
                { val: 1.0, label: "100%" },
                { val: 1.1, label: "110%" },
                { val: 1.2, label: "120%" }
            ]
            delegate: Rectangle {
                id: fsPill
                required property var modelData
                readonly property bool sel: Math.abs(Config.fontScale - modelData.val) < 0.03
                implicitWidth: 42
                implicitHeight: 24
                radius: Config.cornerRadius
                color: sel ? Theme.primary : (fsM.containsMouse ? Theme.surface_variant : Theme.surface)
                border.width: 1
                border.color: sel ? Theme.primary : Theme.outline_variant

                Text {
                    anchors.centerIn: parent
                    text: fsPill.modelData.label
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                    font.bold: fsPill.sel
                    color: fsPill.sel ? Theme.on_primary : Theme.foreground
                }

                MouseArea {
                    id: fsM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: HyprSettings.setConfig("fontScale", fsPill.modelData.val, "UI Font Scale")
                }
            }
        }
    }

    // Save / Reset persistent monitor layout bar
    RowLayout {
        visible: Display.monitors.length > 0
        Layout.fillWidth: true
        spacing: 6

        FooterButton {
            Layout.fillWidth: true
            glyph: "󰆓"
            label: "Save Layout"
            onClicked: Display.saveLayout()
        }

        Rectangle {
            Layout.preferredWidth: 82
            Layout.preferredHeight: 32
            radius: Config.cornerRadius
            color: rstLM.containsMouse ? Theme.alpha(Theme.error, 0.2) : "transparent"
            border.width: 1
            border.color: Theme.outline_variant
            Text {
                anchors.centerIn: parent
                text: "Reset"
                color: rstLM.containsMouse ? Theme.error : Theme.on_surface_variant
                font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10); font.bold: true
            }
            MouseArea {
                id: rstLM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: Display.resetSavedLayout()
            }
        }
    }
}
