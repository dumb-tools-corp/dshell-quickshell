import QtQuick
import QtQuick.Layouts
import "../.."
import ".."

// Interactive drag-and-snap monitor arrangement canvas with overlap resolution
// and Apply/Discard draft controls (extracted from DisplayPanel.qml).
ColumnLayout {
    id: arrangementSection

    required property var panel
    readonly property var root: arrangementSection.panel

    property var draftPositions: ({})
    property bool layoutDirty: false
    property string draggingMonitor: ""

    visible: Display.count >= 1
    Layout.fillWidth: true
    spacing: 6

    function syncDraftFromDisplay() {
        const list = Display.monitors || [];
        const map = ({});
        for (let i = 0; i < list.length; i++) {
            const m = list[i];
            if (!m || !m.name) continue;
            map[m.name] = { x: Math.round(Number(m.x) || 0), y: Math.round(Number(m.y) || 0) };
        }
        arrangementSection.draftPositions = map;
        arrangementSection.layoutDirty = false;
        if (list.length > 0 && !Display.findMonitor(arrangementSection.root.selectedMonitorName)) {
            arrangementSection.root.selectedMonitorName = (Display.externalMonitor ? Display.externalMonitor.name : list[0].name);
        }
    }

    function draftPosFor(mon) {
        if (!mon || !mon.name) return { x: 0, y: 0 };
        const p = arrangementSection.draftPositions && arrangementSection.draftPositions[mon.name];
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

        const norm = Object.assign({}, arrangementSection.draftPositions || ({}));
        for (let i = 0; i < activeMons.length; i++) {
            const m = activeMons[i];
            const p = draftPosFor(m);
            const nx = Math.round(p.x - minX);
            const ny = Math.round(p.y - minY);
            norm[m.name] = { x: nx, y: ny };
            Display.setMonitorPosition(m.name, nx, ny);
        }
        arrangementSection.draftPositions = norm;
        arrangementSection.layoutDirty = false;
    }

    SectionLabel {
        title: "ARRANGEMENT"
        detail: Display.count >= 2
                ? (arrangementSection.layoutDirty ? "Unsaved changes" : "Drag to arrange")
                : (Display.monitors.length > 0 ? Display.monitors[0].name : "")
    }

    Rectangle {
        id: arrangementCanvas
        Layout.fillWidth: true
        implicitHeight: Display.count >= 2 ? 168 : 112
        radius: Config.cornerRadius
        color: Theme.background
        border.width: 1
        border.color: arrangementSection.layoutDirty ? Theme.primary : Theme.outline_variant
        clip: true

        // Compute bounding box & scale factor to fit all monitors comfortably
        readonly property var layoutMetrics: {
            const list = Display.monitors || [];
            // Depend on draftPositions so canvas re-centers when positions update
            const dp = arrangementSection.draftPositions;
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
                readonly property var pos: arrangementSection.draftPosFor(modelData)
                readonly property real sc: arrangementCanvas.layoutMetrics.scale
                readonly property bool isDragging: arrangementSection.draggingMonitor === modelData.name
                readonly property bool isSelected: arrangementSection.root.selectedMonitorName === modelData.name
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
                    preventStealing: true
                    cursorShape: monTile.canDrag
                                 ? (monTile.isDragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor)
                                 : Qt.ArrowCursor
                    onPressed: (mouse) => {
                        arrangementSection.root.selectedMonitorName = monTile.modelData.name;
                        if (!monTile.canDrag) return;
                        const pt = mapToItem(arrangementCanvas, mouse.x, mouse.y);
                        monTile.dragStartMouseX = pt.x;
                        monTile.dragStartMouseY = pt.y;
                        monTile.dragStartWorldX = monTile.pos.x;
                        monTile.dragStartWorldY = monTile.pos.y;
                        monTile.frozenScale = Math.max(0.02, arrangementCanvas.layoutMetrics.scale);
                        arrangementSection.draggingMonitor = monTile.modelData.name;
                    }
                    onPositionChanged: (mouse) => {
                        if (!monTile.isDragging) return;
                        const pt = mapToItem(arrangementCanvas, mouse.x, mouse.y);
                        const dx = (pt.x - monTile.dragStartMouseX) / monTile.frozenScale;
                        const dy = (pt.y - monTile.dragStartMouseY) / monTile.frozenScale;
                        const snapThreshold = Math.round(14 / monTile.frozenScale);
                        const snapped = arrangementSection.computeSnappedPos(
                            monTile.modelData.name,
                            monTile.dragStartWorldX + dx,
                            monTile.dragStartWorldY + dy,
                            snapThreshold
                        );
                        const next = Object.assign({}, arrangementSection.draftPositions || ({}));
                        next[monTile.modelData.name] = snapped;
                        arrangementSection.draftPositions = next;
                        arrangementSection.layoutDirty = true;
                    }
                    onReleased: {
                        if (monTile.isDragging) arrangementSection.draggingMonitor = "";
                    }
                    onCanceled: {
                        if (monTile.isDragging) arrangementSection.draggingMonitor = "";
                    }
                }
            }
        }
    }

    // Apply / Discard bar shown when user drags displays to a new arrangement
    RowLayout {
        visible: Display.count >= 2 && arrangementSection.layoutDirty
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
                textFormat: Text.StyledText
                text: Theme.iconLabel("󰄬", " Apply Layout")
                font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10); font.bold: true
                color: Theme.on_primary
            }

            MouseArea {
                id: applyArrM
                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: arrangementSection.applyDraftLayout()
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
                onClicked: arrangementSection.syncDraftFromDisplay()
            }
        }
    }
}
