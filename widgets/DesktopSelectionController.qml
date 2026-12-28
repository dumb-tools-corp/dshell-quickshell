import QtQuick
import "DesktopStackHelpers.js" as Helpers
import ".."

// Manages desktop multi-selection, marquee drag-select, group drag, live equal-spacing,
// alignment, magnetic snap guides, and desktop layout undo/redo history.
Item {
    id: selCtrl
    visible: false
    width: 0
    height: 0

    required property var desktop
    required property var widgetRepeater
    required property var folderRepeater

    // ---- Multi-Selection, Rubber-Band Marquee, Group Drag & Live Equal-Spacing ----
    property var selectedKeys: []          // ["w:<widgetId>", "f:<folderId>", ...]
    property var groupDragStarts: ({})
    property bool groupDragging: false
    property bool marqueeActive: false
    property real marqueeStartX: 0
    property real marqueeStartY: 0
    property real marqueeCurX: 0
    property real marqueeCurY: 0
    property var marqueeBaseKeys: []

    property bool spacingDragging: false
    property int activeSpacingPx: 16
    property string activeSpacingAxis: "h" // "h" | "v"
    property var spacingDragSnapshot: []
    property real spacingDragStartPos: 0
    property var selectionBounds: ({ x: 0, y: 0, w: 0, h: 0 })

    // ---- Desktop Undo / Redo History ----
    property var desktopUndoStack: []
    property var desktopRedoStack: []
    property bool undoMenuVisible: false

    // ---- Magnetic Snap Guide State ----
    property real snapGuideX: -1
    property real snapGuideY: -1
    property string snapBadgeText: ""
    property real snapBadgeX: 0
    property real snapBadgeY: 0

    Timer {
        id: undoMenuHideTimer
        interval: UxTokens.undoLayoutMs
        repeat: false
        onTriggered: selCtrl.undoMenuVisible = false
    }

    function pushDesktopUndo(label) {
        const snap = Config.captureDesktopSnapshot();
        const next = desktopUndoStack.slice(-11);
        next.push({ label: String(label || "Layout change"), snap: snap });
        desktopUndoStack = next;
        desktopRedoStack = [];
        selCtrl.undoMenuVisible = true;
        undoMenuHideTimer.restart();
    }

    function undoDesktopLayout() {
        if (desktopUndoStack.length === 0) return;
        const curSnap = Config.captureDesktopSnapshot();
        const nextUndo = desktopUndoStack.slice();
        const entry = nextUndo.pop();
        desktopUndoStack = nextUndo;
        const nextRedo = desktopRedoStack.slice(-11);
        nextRedo.push({ label: entry.label, snap: curSnap });
        desktopRedoStack = nextRedo;
        if (desktopUndoStack.length === 0) {
            selCtrl.undoMenuVisible = false;
            undoMenuHideTimer.stop();
        } else {
            selCtrl.undoMenuVisible = true;
            undoMenuHideTimer.restart();
        }
        clearSelection();
        Config.restoreDesktopSnapshot(entry.snap);
        Qt.callLater(selCtrl.desktop.syncStackVisuals);
        Notify.status("Undo: " + entry.label);
    }

    function redoDesktopLayout() {
        if (desktopRedoStack.length === 0) return;
        const curSnap = Config.captureDesktopSnapshot();
        const nextRedo = desktopRedoStack.slice();
        const entry = nextRedo.pop();
        desktopRedoStack = nextRedo;
        const nextUndo = desktopUndoStack.slice(-11);
        nextUndo.push({ label: entry.label, snap: curSnap });
        desktopUndoStack = nextUndo;
        clearSelection();
        Config.restoreDesktopSnapshot(entry.snap);
        Qt.callLater(selCtrl.desktop.syncStackVisuals);
        Notify.status("Redo: " + entry.label);
    }

    function selectedWidgetIds() {
        const out = [];
        for (let i = 0; i < selectedKeys.length; i++) {
            const k = String(selectedKeys[i]);
            if (k.indexOf("w:") === 0) out.push(k.slice(2));
        }
        return out;
    }

    function stackSelectedWidgets() {
        const wids = selectedWidgetIds();
        if (wids.length < 2) return;
        pushDesktopUndo("Stack " + wids.length + " widgets");
        const hydrated = wids.filter(id => selCtrl.desktop.widgetHasData(id));
        const unhydrated = wids.filter(id => !selCtrl.desktop.widgetHasData(id));
        const ordered = hydrated.concat(unhydrated);
        const anchorId = ordered[0];
        const sid = Config.stackWidgets(selCtrl.desktop.screenName, ordered, anchorId);
        if (sid) {
            clearSelection();
            Qt.callLater(() => selCtrl.desktop.reconcileStackHydration(sid));
            Notify.status("Stacked " + ordered.length + " widgets · click dots to shuffle");
        }
    }

    function isKeySelected(key) {
        return selectedKeys.indexOf(key) >= 0;
    }

    function allVisibleDesktopItems() {
        const out = [];
        for (let i = 0; i < widgetRepeater.count; i++) {
            const ldr = widgetRepeater.itemAt(i);
            if (ldr && ldr.active && ldr.item && ldr.item.visible && ldr.item.isStackTop) {
                out.push({ key: "w:" + ldr.modelData.id, kind: "w", id: String(ldr.modelData.id), item: ldr.item });
            }
        }
        for (let j = 0; j < folderRepeater.count; j++) {
            const fc = folderRepeater.itemAt(j);
            if (fc && fc.visible) {
                out.push({ key: "f:" + fc.folderId, kind: "f", id: String(fc.folderId), item: fc });
            }
        }
        return out;
    }

    function getSelectedEntries() {
        const all = allVisibleDesktopItems();
        const out = [];
        for (let i = 0; i < all.length; i++) {
            if (selectedKeys.indexOf(all[i].key) >= 0) out.push(all[i]);
        }
        return out;
    }

    function syncSelectionVisuals() {
        const res = Helpers.computeSelectionBounds(allVisibleDesktopItems(), selectedKeys);
        selCtrl.selectionBounds = res.bounds;
        if (res.count >= 2 && !selCtrl.spacingDragging) {
            const axis = Helpers.detectSpacingAxis(res.selItems);
            selCtrl.activeSpacingAxis = axis;
            selCtrl.activeSpacingPx = Helpers.computeAverageGap(res.selItems, axis);
        }
    }

    function clearSelection() {
        if (selectedKeys.length === 0) return;
        selectedKeys = [];
        syncSelectionVisuals();
    }

    function removeSelectedItems() {
        const sel = getSelectedEntries();
        if (sel.length === 0) return;
        pushDesktopUndo("Remove " + sel.length + " item" + (sel.length === 1 ? "" : "s"));
        const widgetIds = [];
        const folderIds = [];
        for (let i = 0; i < sel.length; i++) {
            if (sel[i].kind === "w") widgetIds.push(sel[i].id);
            else folderIds.push(sel[i].id);
        }
        selectedKeys = [];
        syncSelectionVisuals();
        Config.batchRemoveDesktopItems(selCtrl.desktop.screenName, widgetIds, folderIds);
        selCtrl.desktop.scheduleFolderContrast(false);
    }

    function toggleKeySelection(key) {
        const next = selectedKeys.slice();
        const idx = next.indexOf(key);
        if (idx >= 0) next.splice(idx, 1);
        else next.push(key);
        selectedKeys = next;
        syncSelectionVisuals();
    }

    function updateMarqueeSelection() {
        selectedKeys = Helpers.collectMarqueeKeys(
            allVisibleDesktopItems(), marqueeBaseKeys,
            marqueeStartX, marqueeStartY, marqueeCurX, marqueeCurY
        );
        syncSelectionVisuals();
    }

    function beginGroupDrag() {
        const sel = getSelectedEntries();
        const starts = ({});
        for (let i = 0; i < sel.length; i++) {
            starts[sel[i].key] = { x: sel[i].item.x, y: sel[i].item.y };
        }
        groupDragStarts = starts;
        groupDragging = true;
    }

    function moveGroupDrag(anchorKey, dx, dy) {
        if (!groupDragging || Object.keys(groupDragStarts).length === 0) {
            beginGroupDrag();
        }
        const sel = getSelectedEntries();
        for (let i = 0; i < sel.length; i++) {
            const e = sel[i];
            if (e.key === anchorKey) continue;
            const st = groupDragStarts[e.key];
            if (!st) continue;
            const c = (e.item && typeof e.item.clampPosition === "function")
                ? e.item.clampPosition(st.x + dx, st.y + dy, e.item.width, e.item.height)
                : { x: Math.round(st.x + dx), y: Math.round(st.y + dy) };
            e.item.x = c.x;
            e.item.y = c.y;
        }
        syncSelectionVisuals();
    }

    function commitEntries(entries) {
        if (entries.length > 0) pushDesktopUndo("Move / align items");
        const widgetPatches = [];
        const folderPatches = [];
        const batchSet = {};
        for (let i = 0; i < entries.length; i++) {
            if (entries[i] && entries[i].key) batchSet[entries[i].key] = true;
        }
        // Build static obstacles outside this batch so moved items cannot land on top of unselected widgets/files
        const staticWidgetObs = [];
        const staticFolderObs = [];
        const all = allVisibleDesktopItems();
        for (let i = 0; i < all.length; i++) {
            if (batchSet[all[i].key]) continue;
            const rect = { x: all[i].item.x, y: all[i].item.y, w: all[i].item.width, h: all[i].item.height };
            if (all[i].kind === "w") staticWidgetObs.push(rect);
            else staticFolderObs.push(rect);
        }
        const placedWidgets = [];
        const placedFolders = [];
        const hBounds = _axisBounds("h");
        const vBounds = _axisBounds("v");
        for (let i = 0; i < entries.length; i++) {
            const e = entries[i];
            const it = e.item;
            if (!it) continue;
            let c = (typeof it.clampPosition === "function")
                ? it.clampPosition(it.x, it.y, it.width, it.height)
                : { x: Math.round(it.x), y: Math.round(it.y) };
            if (hBounds.max > hBounds.min && vBounds.max > vBounds.min) {
                const obs = e.kind === "f"
                    ? staticWidgetObs.concat(staticFolderObs, placedWidgets, placedFolders)
                    : staticFolderObs.concat(placedFolders);
                c = Helpers.resolveNonOverlappingPos(
                    c.x, c.y, it.width, it.height, obs,
                    hBounds.min, hBounds.max, vBounds.min, vBounds.max, 8
                );
            }
            it.x = c.x;
            it.y = c.y;
            if (e.kind === "w") {
                placedWidgets.push({ x: c.x, y: c.y, w: it.width, h: it.height });
                const patchObj = { x: c.x, y: c.y, width: it.width, height: it.height, expanded: !!it.expanded };
                const stInfo = selCtrl.desktop.findStackForWidgetOnScreen(e.id);
                if (stInfo) {
                    for (let m = 0; m < stInfo.stack.members.length; m++) {
                        widgetPatches.push({ id: String(stInfo.stack.members[m]), patch: patchObj });
                    }
                } else {
                    widgetPatches.push({ id: e.id, patch: patchObj });
                }
            } else {
                placedFolders.push({ x: c.x, y: c.y, w: it.width, h: it.height });
                folderPatches.push({
                    id: e.id,
                    patch: { x: c.x, y: c.y, width: it.width, height: it.height, expanded: false }
                });
            }
        }
        Config.batchUpdateDesktopItems(selCtrl.desktop.screenName, widgetPatches, folderPatches);
        Qt.callLater(selCtrl.syncSelectionVisuals);
        if (folderPatches.length > 0) selCtrl.desktop.scheduleFolderContrast(false);
    }

    function finishGroupDrag() {
        const sel = getSelectedEntries();
        groupDragging = false;
        commitEntries(sel);
        groupDragStarts = ({});
    }

    function _axisBounds(axis) {
        const bw = selCtrl.desktop ? Number(selCtrl.desktop.width) || 0 : 0;
        const bh = selCtrl.desktop ? Number(selCtrl.desktop.height) || 0 : 0;
        if (axis === "h") {
            return { min: ShellState.desktopSafeLeft, max: bw >= 200 ? (bw - ShellState.desktopSafeRight) : 0 };
        }
        return { min: ShellState.desktopSafeTop, max: bh >= 200 ? (bh - ShellState.desktopSafeBottom) : 0 };
    }

    function resolveItemPosition(activeItem, rx, ry, w, h, avoidWidgets, avoidFolders) {
        const hBounds = _axisBounds("h");
        const vBounds = _axisBounds("v");
        if (hBounds.max <= hBounds.min || vBounds.max <= vBounds.min) {
            return { x: Math.round(rx), y: Math.round(ry) };
        }
        const exStack = (activeItem && activeItem.widgetId)
            ? selCtrl.desktop.findStackForWidgetOnScreen(activeItem.widgetId)
            : null;
        const obstacles = [];
        if (avoidWidgets !== false) {
            for (let i = 0; i < widgetRepeater.count; i++) {
                const ldr = widgetRepeater.itemAt(i);
                if (ldr && ldr.item && ldr.item !== activeItem && ldr.active && ldr.item.visible && ldr.item.isStackTop) {
                    if (exStack && exStack.stack.members.indexOf(String(ldr.modelData.id)) >= 0) continue;
                    obstacles.push({ x: ldr.item.x, y: ldr.item.y, w: ldr.item.width, h: ldr.item.height });
                }
            }
        }
        if (avoidFolders !== false) {
            for (let j = 0; j < folderRepeater.count; j++) {
                const fc = folderRepeater.itemAt(j);
                if (fc && fc !== activeItem && fc.visible) {
                    obstacles.push({ x: fc.x, y: fc.y, w: fc.width, h: fc.height });
                }
            }
        }
        return Helpers.resolveNonOverlappingPos(
            rx, ry, w, h, obstacles,
            hBounds.min, hBounds.max, vBounds.min, vBounds.max, 8
        );
    }

    function distributeEqually(axis) {
        const sel = getSelectedEntries();
        if (sel.length < 2) return;
        selCtrl.activeSpacingAxis = axis;
        const sorted = sel.slice().sort((a, b) => axis === "h" ? (a.item.x - b.item.x) : (a.item.y - b.item.y));
        const desiredGap = Helpers.computeDistributeGap(sorted, axis);
        const sizes = sorted.map(e => axis === "h" ? e.item.width : e.item.height);
        const startPos = axis === "h" ? sorted[0].item.x : sorted[0].item.y;
        const bounds = _axisBounds(axis);
        const layout = Helpers.computeClampedLinearLayout(sizes, startPos, desiredGap, bounds.min, bounds.max);
        const crossBounds = _axisBounds(axis === "h" ? "v" : "h");
        let maxCross = 0;
        for (let i = 0; i < sorted.length; i++) {
            maxCross = Math.max(maxCross, axis === "h" ? sorted[i].item.height : sorted[i].item.width);
        }
        let crossAnchor = axis === "h" ? sorted[0].item.y : sorted[0].item.x;
        if (crossBounds.max > crossBounds.min) {
            crossAnchor = Math.max(crossBounds.min, Math.min(crossAnchor, Math.max(crossBounds.min, crossBounds.max - maxCross)));
        }
        for (let i = 0; i < sorted.length; i++) {
            const it = sorted[i].item;
            const pos = layout.positions[i];
            const tx = axis === "h" ? pos : crossAnchor;
            const ty = axis === "h" ? crossAnchor : pos;
            const c = it.clampPosition(tx, ty, it.width, it.height);
            it.x = c.x;
            it.y = c.y;
        }
        selCtrl.activeSpacingPx = layout.gap;
        commitEntries(sorted);
        Notify.status("Spaced " + sorted.length + " items equally (" + layout.gap + "px)");
    }

    function beginLiveSpacing(axis) {
        const sel = getSelectedEntries();
        if (sel.length < 2) return;
        selCtrl.activeSpacingAxis = axis || Helpers.detectSpacingAxis(sel);
        const sorted = sel.slice().sort((a, b) => selCtrl.activeSpacingAxis === "h" ? (a.item.x - b.item.x) : (a.item.y - b.item.y));
        selCtrl.spacingDragSnapshot = sorted;
        selCtrl.spacingDragStartPos = selCtrl.activeSpacingAxis === "h" ? sorted[0].item.x : sorted[0].item.y;
        selCtrl.activeSpacingPx = Helpers.computeAverageGap(sorted, selCtrl.activeSpacingAxis);
        selCtrl.spacingDragging = true;
    }

    function updateLiveSpacing(gapPx) {
        if (!selCtrl.spacingDragging || selCtrl.spacingDragSnapshot.length < 2) return;
        const gap = Math.max(0, Math.min(140, Math.round(gapPx)));
        const axis = selCtrl.activeSpacingAxis;
        const sorted = selCtrl.spacingDragSnapshot;
        const sizes = sorted.map(e => axis === "h" ? e.item.width : e.item.height);
        const bounds = _axisBounds(axis);
        const layout = Helpers.computeClampedLinearLayout(sizes, selCtrl.spacingDragStartPos, gap, bounds.min, bounds.max);
        selCtrl.activeSpacingPx = layout.gap;
        for (let i = 0; i < sorted.length; i++) {
            const it = sorted[i].item;
            const pos = layout.positions[i];
            const tx = axis === "h" ? pos : it.x;
            const ty = axis === "h" ? it.y : pos;
            const c = it.clampPosition(tx, ty, it.width, it.height);
            it.x = c.x;
            it.y = c.y;
        }
        syncSelectionVisuals();
    }

    function endLiveSpacing() {
        if (!selCtrl.spacingDragging) return;
        selCtrl.spacingDragging = false;
        commitEntries(selCtrl.spacingDragSnapshot);
        selCtrl.spacingDragSnapshot = [];
    }

    function alignSelection(mode) {
        const sel = getSelectedEntries();
        if (sel.length < 2) return;
        if (mode === "top") {
            let minY = 1e9;
            for (let i = 0; i < sel.length; i++) minY = Math.min(minY, sel[i].item.y);
            for (let i = 0; i < sel.length; i++) sel[i].item.y = Math.round(minY);
        } else if (mode === "left") {
            let minX = 1e9;
            for (let i = 0; i < sel.length; i++) minX = Math.min(minX, sel[i].item.x);
            for (let i = 0; i < sel.length; i++) sel[i].item.x = Math.round(minX);
        } else if (mode === "grid") {
            const sorted = sel.slice().sort((a, b) => (a.item.y - b.item.y) || (a.item.x - b.item.x));
            let originX = 1e9, originY = 1e9, cellW = 0, cellH = 0;
            for (let i = 0; i < sorted.length; i++) {
                originX = Math.min(originX, sorted[i].item.x);
                originY = Math.min(originY, sorted[i].item.y);
                cellW = Math.max(cellW, sorted[i].item.width);
                cellH = Math.max(cellH, sorted[i].item.height);
            }
            const gap = Math.max(12, selCtrl.activeSpacingPx || 16);
            const cols = Math.max(2, Math.ceil(Math.sqrt(sorted.length)));
            const rows = Math.ceil(sorted.length / cols);
            const hBounds = _axisBounds("h");
            const vBounds = _axisBounds("v");
            const grid = Helpers.computeClampedGridLayout(
                originX, originY, cols, rows, cellW, cellH, gap,
                hBounds.min, hBounds.max, vBounds.min, vBounds.max
            );
            for (let i = 0; i < sorted.length; i++) {
                const col = i % cols;
                const row = Math.floor(i / cols);
                const it = sorted[i].item;
                const c = it.clampPosition(
                    grid.originX + col * (cellW + grid.gapX),
                    grid.originY + row * (cellH + grid.gapY),
                    it.width, it.height
                );
                it.x = c.x;
                it.y = c.y;
            }
        }
        commitEntries(sel);
    }

    function clearSnapGuides() {
        selCtrl.snapGuideX = -1;
        selCtrl.snapGuideY = -1;
        selCtrl.snapBadgeText = "";
    }

    function collectSiblingRects(excludeItem) {
        const rects = [];
        const exStack = (excludeItem && excludeItem.widgetId)
            ? selCtrl.desktop.findStackForWidgetOnScreen(excludeItem.widgetId)
            : null;
        for (let i = 0; i < widgetRepeater.count; i++) {
            const ldr = widgetRepeater.itemAt(i);
            if (ldr && ldr.item && ldr.item !== excludeItem && ldr.active && ldr.item.visible && ldr.item.isStackTop) {
                if (excludeItem && excludeItem.selected && ldr.item.selected) continue;
                if (exStack && exStack.stack.members.indexOf(String(ldr.modelData.id)) >= 0) continue;
                rects.push({ x: ldr.item.x, y: ldr.item.y, w: ldr.item.width, h: ldr.item.height });
            }
        }
        for (let j = 0; j < folderRepeater.count; j++) {
            const fc = folderRepeater.itemAt(j);
            if (fc && fc !== excludeItem && fc.visible) {
                if (excludeItem && excludeItem.selected && fc.selected) continue;
                rects.push({ x: fc.x, y: fc.y, w: fc.width, h: fc.height });
            }
        }
        return rects;
    }

    function computeSnap(activeItem, rx, ry, w, h) {
        const gap = Math.max(8, Theme.popupGapLeft);
        const margin = ShellState.desktopSafeLeft;
        const topSafe = ShellState.desktopSafeTop;
        const siblings = collectSiblingRects(activeItem);
        const res = Helpers.computeSnap(
            rx, ry, w, h,
            selCtrl.desktop.width, selCtrl.desktop.height,
            topSafe, margin, gap, siblings
        );
        selCtrl.snapGuideX = res.guideX;
        selCtrl.snapGuideY = res.guideY;
        selCtrl.snapBadgeX = res.badgeX;
        selCtrl.snapBadgeY = res.badgeY;
        selCtrl.snapBadgeText = res.badgeText;
        return { x: res.x, y: res.y };
    }
}
