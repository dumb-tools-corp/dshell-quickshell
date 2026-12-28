.pragma library

// Pure JS helpers for desktop widget stacks, magnetic snap guides, marquee selection,
// equal spacing, and alignment math (extracted from Desktop.qml).

function screenStacksForScreen(allStacks, screenName, isPrimaryScreen) {
    const all = Array.isArray(allStacks) ? allStacks : [];
    const out = [];
    for (let i = 0; i < all.length; i++) {
        const st = all[i];
        if (!st || !Array.isArray(st.members)) continue;
        const sc = String(st.screen || "");
        if (sc === screenName || (sc.length === 0 && isPrimaryScreen)) {
            out.push(st);
        }
    }
    return out;
}

function findStackForWidgetOnScreenInStacks(allStacks, screenName, isPrimaryScreen, wid) {
    const key = String(wid || "");
    if (!key) return null;
    const stacks = screenStacksForScreen(allStacks, screenName, isPrimaryScreen);
    for (let i = 0; i < stacks.length; i++) {
        const st = stacks[i];
        const mIdx = st.members.indexOf(key);
        if (mIdx >= 0) return { stack: st, index: i, memberIndex: mIdx };
    }
    return null;
}

function computeStackDropTarget(draggedWid, dragStack, gx, gy, gw, gh, candidates) {
    let bestId = "";
    let bestRatio = 0.38;
    const dragArea = Math.max(1, gw * gh);

    for (let i = 0; i < candidates.length; i++) {
        const c = candidates[i];
        if (c.id === draggedWid) continue;
        if (dragStack && dragStack.stack.members.indexOf(c.id) >= 0) continue;

        const ix = Math.max(0, Math.min(gx + gw, c.x + c.w) - Math.max(gx, c.x));
        const iy = Math.max(0, Math.min(gy + gh, c.y + c.h) - Math.max(gy, c.y));
        const inter = ix * iy;
        const ratio = inter / Math.min(dragArea, Math.max(1, c.w * c.h));
        if (ratio > bestRatio) {
            bestRatio = ratio;
            bestId = c.id;
        }
    }
    return bestId;
}

function computeSnap(rx, ry, w, h, screenW, screenH, topSafe, margin, gap, siblings) {
    const snapDist = 9;
    let bestX = rx;
    let bestDx = snapDist + 1;
    let guideX = -1;

    let bestY = ry;
    let bestDy = snapDist + 1;
    let guideY = -1;

    function tryX(candidateX, lineX) {
        const d = Math.abs(rx - candidateX);
        if (d < bestDx) { bestDx = d; bestX = candidateX; guideX = lineX; }
    }
    function tryY(candidateY, lineY) {
        const d = Math.abs(ry - candidateY);
        if (d < bestDy) { bestDy = d; bestY = candidateY; guideY = lineY; }
    }

    // Screen edges & center
    tryX(margin, margin);
    tryX(screenW - margin - w, screenW - margin);
    tryX((screenW - w) / 2, screenW / 2);

    tryY(topSafe, topSafe);
    tryY(screenH - margin - h, screenH - margin);
    tryY((screenH - h) / 2, screenH / 2);

    // Sibling edges, centers & tidy gap
    for (let i = 0; i < siblings.length; i++) {
        const s = siblings[i];
        tryX(s.x, s.x);
        tryX(s.x + s.w - w, s.x + s.w);
        tryX(s.x + s.w + gap, s.x + s.w + gap);
        tryX(s.x - gap - w, s.x - gap);
        tryX(s.x + s.w / 2 - w / 2, s.x + s.w / 2);

        tryY(s.y, s.y);
        tryY(s.y + s.h - h, s.y + s.h);
        tryY(s.y + s.h + gap, s.y + s.h + gap);
        tryY(s.y - gap - h, s.y - gap);
        tryY(s.y + s.h / 2 - h / 2, s.y + s.h / 2);
    }

    // Soft 16px grid fallback when not snapped to a sibling or edge
    if (guideX < 0) bestX = Math.round(rx / 16) * 16;
    if (guideY < 0) bestY = Math.round(ry / 16) * 16;

    return {
        x: Math.round(bestX),
        y: Math.round(bestY),
        guideX: guideX,
        guideY: guideY,
        badgeX: Math.max(12, Math.min(screenW - 120, bestX)),
        badgeY: Math.max(topSafe, bestY - 26),
        badgeText: Math.round(bestX) + ", " + Math.round(bestY)
    };
}

function detectSpacingAxis(entries) {
    if (entries.length < 2) return "h";
    let minCx = 1e9, maxCx = -1e9, minCy = 1e9, maxCy = -1e9;
    for (let i = 0; i < entries.length; i++) {
        const it = entries[i].item;
        const cx = it.x + it.width / 2;
        const cy = it.y + it.height / 2;
        minCx = Math.min(minCx, cx); maxCx = Math.max(maxCx, cx);
        minCy = Math.min(minCy, cy); maxCy = Math.max(maxCy, cy);
    }
    return (maxCx - minCx) >= (maxCy - minCy) ? "h" : "v";
}

function computeAverageGap(entries, axis) {
    if (entries.length < 2) return 16;
    const sorted = entries.slice().sort(function (a, b) {
        return axis === "h" ? (a.item.x - b.item.x) : (a.item.y - b.item.y);
    });
    let sum = 0;
    for (let i = 1; i < sorted.length; i++) {
        const prev = sorted[i - 1].item;
        const cur = sorted[i].item;
        sum += axis === "h" ? (cur.x - (prev.x + prev.width)) : (cur.y - (prev.y + prev.height));
    }
    return Math.max(0, Math.round(sum / (sorted.length - 1)));
}

function computeDistributeGap(sorted, axis) {
    if (sorted.length < 3) return 16;
    const first = sorted[0].item;
    const last = sorted[sorted.length - 1].item;
    const totalSpan = axis === "h"
        ? ((last.x + last.width) - first.x)
        : ((last.y + last.height) - first.y);
    let sumSize = 0;
    for (let i = 0; i < sorted.length; i++) {
        sumSize += axis === "h" ? sorted[i].item.width : sorted[i].item.height;
    }
    return Math.max(4, Math.round((totalSpan - sumSize) / (sorted.length - 1)));
}

// Compute non-overlapping linear positions along one axis clamped inside [minBound, maxBound].
// Shifts the whole group inward if placing from startPos would hit maxBound (preventing items
// near the bottom/right screen edge from clamping onto the same coordinate and stacking).
function computeClampedLinearLayout(sizes, startPos, gap, minBound, maxBound) {
    const n = Array.isArray(sizes) ? sizes.length : 0;
    if (n === 0) return { positions: [], gap: 0 };
    const lo = Math.round(Number(minBound) || 0);
    const hi = Math.round(Number(maxBound) || 0);
    let sumSizes = 0;
    for (let i = 0; i < n; i++) sumSizes += Math.max(0, Number(sizes[i]) || 0);

    let effGap = Math.max(0, Math.round(Number(gap) || 0));
    const hasValidBounds = hi > lo;
    if (hasValidBounds && n > 1) {
        const availSpan = hi - lo;
        if (sumSizes + effGap * (n - 1) > availSpan) {
            effGap = Math.max(0, Math.floor((availSpan - sumSizes) / (n - 1)));
        }
    }

    const totalSpan = sumSizes + effGap * Math.max(0, n - 1);
    let cursor = Math.round(Number(startPos) || 0);
    if (hasValidBounds) {
        const maxStart = Math.max(lo, hi - totalSpan);
        cursor = Math.max(lo, Math.min(cursor, maxStart));
    }

    const positions = [];
    for (let i = 0; i < n; i++) {
        positions.push(Math.round(cursor));
        cursor += Math.max(0, Number(sizes[i]) || 0) + effGap;
    }
    return { positions: positions, gap: effGap };
}

// Compute clamped origin and per-axis gaps for a tidy grid so rows/columns stay inside screen bounds.
function computeClampedGridLayout(originX, originY, cols, rows, cellW, cellH, gap, minX, maxX, minY, maxY) {
    const c = Math.max(1, Math.round(Number(cols) || 1));
    const r = Math.max(1, Math.round(Number(rows) || 1));
    const cw = Math.max(1, Number(cellW) || 1);
    const ch = Math.max(1, Number(cellH) || 1);
    const baseGap = Math.max(0, Math.round(Number(gap) || 0));

    const xLo = Math.round(Number(minX) || 0);
    const xHi = Math.round(Number(maxX) || 0);
    const yLo = Math.round(Number(minY) || 0);
    const yHi = Math.round(Number(maxY) || 0);

    let gapX = baseGap;
    if (xHi > xLo && c > 1 && c * cw + gapX * (c - 1) > (xHi - xLo)) {
        gapX = Math.max(0, Math.floor(((xHi - xLo) - c * cw) / (c - 1)));
    }
    let gapY = baseGap;
    if (yHi > yLo && r > 1 && r * ch + gapY * (r - 1) > (yHi - yLo)) {
        gapY = Math.max(0, Math.floor(((yHi - yLo) - r * ch) / (r - 1)));
    }

    const gridW = c * cw + Math.max(0, c - 1) * gapX;
    const gridH = r * ch + Math.max(0, r - 1) * gapY;
    let ox = Math.round(Number(originX) || 0);
    let oy = Math.round(Number(originY) || 0);
    if (xHi > xLo) ox = Math.max(xLo, Math.min(ox, Math.max(xLo, xHi - gridW)));
    if (yHi > yLo) oy = Math.max(yLo, Math.min(oy, Math.max(yLo, yHi - gridH)));

    return { originX: ox, originY: oy, gapX: gapX, gapY: gapY };
}

// Resolve a non-overlapping desktop position (tx, ty) for a w x h item inside
// [minX..maxX, minY..maxY], avoiding every obstacle rect { x, y, w, h } with `gap` spacing.
function resolveNonOverlappingPos(tx, ty, w, h, obstacles, minX, maxX, minY, maxY, gap) {
    const iw = Math.max(1, Math.round(Number(w) || 96));
    const ih = Math.max(1, Math.round(Number(h) || 102));
    const pad = Math.max(0, Math.round(Number(gap) || 8));
    const loX = Math.round(Number(minX) || 0);
    const loY = Math.round(Number(minY) || 0);
    const hiX = Math.max(loX, Math.round((Number(maxX) || (loX + iw)) - iw));
    const hiY = Math.max(loY, Math.round((Number(maxY) || (loY + ih)) - ih));

    function clampX(v) { return Math.max(loX, Math.min(hiX, Math.round(v))); }
    function clampY(v) { return Math.max(loY, Math.min(hiY, Math.round(v))); }

    const cx = clampX(tx);
    const cy = clampY(ty);
    const list = Array.isArray(obstacles) ? obstacles : [];

    function overlaps(px, py, p) {
        for (let i = 0; i < list.length; i++) {
            const o = list[i];
            if (!o) continue;
            if (px < o.x + o.w + p && px + iw + p > o.x && py < o.y + o.h + p && py + ih + p > o.y) {
                return true;
            }
        }
        return false;
    }

    if (!overlaps(cx, cy, 0)) return { x: cx, y: cy };

    let best = null;
    let bestD2 = 1e18;

    function consider(px, py, p) {
        const nx = clampX(px);
        const ny = clampY(py);
        if (overlaps(nx, ny, p)) return;
        const dx = nx - cx;
        const dy = ny - cy;
        const d2 = dx * dx + dy * dy;
        if (d2 < bestD2) {
            bestD2 = d2;
            best = { x: nx, y: ny };
        }
    }

    // 1. Try positions snugly adjacent to every obstacle
    for (let i = 0; i < list.length; i++) {
        const o = list[i];
        if (!o) continue;
        consider(o.x - iw - pad, cy, 0);
        consider(o.x + o.w + pad, cy, 0);
        consider(cx, o.y - ih - pad, 0);
        consider(cx, o.y + o.h + pad, 0);
        consider(o.x - iw - pad, o.y, 0);
        consider(o.x + o.w + pad, o.y, 0);
        consider(o.x, o.y - ih - pad, 0);
        consider(o.x, o.y + o.h + pad, 0);
    }
    if (best) return best;

    // 2. Expanding ring search around desired (cx, cy)
    const step = 24;
    const maxRing = Math.ceil(Math.max(hiX - loX, hiY - loY) / step) + 1;
    for (let r = 1; r <= maxRing; r++) {
        const d = r * step;
        for (let ox = -d; ox <= d; ox += step) {
            consider(cx + ox, cy - d, 0);
            consider(cx + ox, cy + d, 0);
        }
        for (let oy = -d + step; oy < d; oy += step) {
            consider(cx - d, cy + oy, 0);
            consider(cx + d, cy + oy, 0);
        }
        if (best) return best;
    }

    return { x: cx, y: cy };
}

function collectMarqueeKeys(allItems, baseKeys, startX, startY, curX, curY) {
    const rx = Math.min(startX, curX);
    const ry = Math.min(startY, curY);
    const rw = Math.abs(curX - startX);
    const rh = Math.abs(curY - startY);
    const next = baseKeys.slice();
    for (let i = 0; i < allItems.length; i++) {
        const it = allItems[i].item;
        const intersects = !(it.x + it.width < rx || it.x > rx + rw || it.y + it.height < ry || it.y > ry + rh);
        if (intersects && next.indexOf(allItems[i].key) < 0) {
            next.push(allItems[i].key);
        }
    }
    return next;
}

function computeSelectionBounds(allItems, selectedKeys) {
    let minX = 1e9, minY = 1e9, maxX = -1e9, maxY = -1e9;
    const selItems = [];
    for (let i = 0; i < allItems.length; i++) {
        if (selectedKeys.indexOf(allItems[i].key) >= 0) {
            const it = allItems[i].item;
            minX = Math.min(minX, it.x);
            minY = Math.min(minY, it.y);
            maxX = Math.max(maxX, it.x + it.width);
            maxY = Math.max(maxY, it.y + it.height);
            selItems.push(allItems[i]);
        }
    }
    return {
        count: selItems.length,
        selItems: selItems,
        bounds: selItems.length > 0
            ? { x: minX, y: minY, w: maxX - minX, h: maxY - minY }
            : { x: 0, y: 0, w: 0, h: 0 }
    };
}

// ---- Screen stack / hydration / z-order / config application helpers ----
// These operate on the live Desktop root and receive a context object with the
// widget/folder repeaters, Config singleton, WidgetRegistry and focus cooldown timer.

function screenStacks(root, ctx) {
    return screenStacksForScreen(ctx.config.desktopWidgetStacks, root.screenName, root.isPrimaryScreen);
}

function findStackForWidgetOnScreen(root, ctx, wid) {
    return findStackForWidgetOnScreenInStacks(ctx.config.desktopWidgetStacks, root.screenName, root.isPrimaryScreen, wid);
}

function getScreenWidgetConfig(root, ctx, widgetId) {
    const byMon = ctx.config.desktopWidgetsByMonitor;
    const monMap = (byMon && typeof byMon === "object" && root.screenName) ? byMon[root.screenName] : null;
    const hasExplicitMon = !!(monMap && typeof monMap === "object" && Object.keys(monMap).length > 0);
    if (hasExplicitMon) {
        if (monMap.hasOwnProperty(widgetId) && monMap[widgetId] && typeof monMap[widgetId] === "object") {
            return ctx.config.getWidgetConfigForScreen(root.screenName, widgetId);
        }
        if (!root.isPrimaryScreen) return { enabled: false };
    } else if (!root.isPrimaryScreen) {
        return { enabled: false };
    }
    return ctx.config.getWidgetConfigForScreen(root.screenName, widgetId);
}

function findWidgetLoader(root, ctx, wid) {
    const key = String(wid || "");
    const widgetRepeater = ctx.widgetRepeater;
    for (let i = 0; i < widgetRepeater.count; i++) {
        const ldr = widgetRepeater.itemAt(i);
        if (ldr && ldr.active && ldr.item && String(ldr.modelData.id) === key) return ldr;
    }
    return null;
}

function widgetHasData(root, ctx, wid) {
    const ldr = findWidgetLoader(root, ctx, wid);
    if (!ldr || !ldr.item) return false;
    return ldr.item.hasData !== false;
}

function syncStackVisuals(root, ctx) {
    const widgetRepeater = ctx.widgetRepeater;
    for (let i = 0; i < widgetRepeater.count; i++) {
        const ldr = widgetRepeater.itemAt(i);
        if (!ldr || !ldr.active || !ldr.item) continue;
        const wid = String(ldr.modelData.id);
        const info = findStackForWidgetOnScreen(root, ctx, wid);
        if (info) {
            const st = info.stack;
            const activeIdx = Math.max(0, Math.min(st.members.length - 1, Number(st.activeIndex) || 0));
            const isTop = (info.memberIndex === activeIdx);
            const names = [];
            for (let m = 0; m < st.members.length; m++) {
                const meta = ctx.widgetRegistry.byId(String(st.members[m]));
                names.push(meta ? meta.name : String(st.members[m]));
            }
            const sid = String(st.id || "");
            const dirMap = root.stackSwitchDirs || {};
            const dir = dirMap[sid] ? Number(dirMap[sid]) : ((activeIdx < Number(ldr.item.stackIndex)) ? -1 : 1);
            ldr.item.stackId = sid;
            ldr.item.stackCount = st.members.length;
            ldr.item.stackIndex = activeIdx;
            ldr.item.stackMemberNames = names;
            ldr.item.stackSwitchDir = dir;
            ldr.item.isStackTop = isTop;
            if (isTop) {
                if (ldr.z < root.topZ) bringToFront(root, ctx, ldr);
            } else {
                ldr.z = 1;
            }
        } else {
            ldr.item.stackId = "";
            ldr.item.stackCount = 0;
            ldr.item.stackIndex = 0;
            ldr.item.stackMemberNames = [];
            ldr.item.isStackTop = true;
        }
    }
}

function reconcileStackHydration(root, ctx, targetStackId) {
    const stacks = screenStacks(root, ctx);
    for (let i = 0; i < stacks.length; i++) {
        const st = stacks[i];
        if (!st || !Array.isArray(st.members) || st.members.length < 2) continue;
        if (targetStackId && String(st.id) !== String(targetStackId)) continue;
        const curIdx = Math.max(0, Math.min(st.members.length - 1, Number(st.activeIndex) || 0));
        const curWid = String(st.members[curIdx]);
        if (!widgetHasData(root, ctx, curWid)) {
            for (let j = 0; j < st.members.length; j++) {
                if (widgetHasData(root, ctx, String(st.members[j]))) {
                    ctx.config.setStackActiveIndex(st.id, j, false);
                    break;
                }
            }
        }
    }
    syncStackVisuals(root, ctx);
}

function handleWidgetHydrationChange(root, ctx, wid, nowHasData) {
    const key = String(wid || "");
    const prev = root._prevHasData.hasOwnProperty(key) ? !!root._prevHasData[key] : null;
    const nextMap = Object.assign({}, root._prevHasData);
    nextMap[key] = !!nowHasData;
    root._prevHasData = nextMap;

    const info = findStackForWidgetOnScreen(root, ctx, key);
    if (!info) return;
    const st = info.stack;
    const activeIdx = Math.max(0, Math.min(st.members.length - 1, Number(st.activeIndex) || 0));
    const curLdr = findWidgetLoader(root, ctx, String(st.members[activeIdx]));
    if (curLdr && curLdr.item && (curLdr.item.dragging || curLdr.item.resizing)) return;

    if (prev === false && nowHasData === true) {
        if (info.memberIndex !== activeIdx) ctx.config.setStackActiveIndex(st.id, info.memberIndex, false);
    } else if (nowHasData === false && info.memberIndex === activeIdx) {
        reconcileStackHydration(root, ctx, st.id);
    }
    syncStackVisuals(root, ctx);
}

function updateStackDropTarget(root, ctx, draggedWid, gx, gy, gw, gh) {
    const dragStack = findStackForWidgetOnScreen(root, ctx, draggedWid);
    const widgetRepeater = ctx.widgetRepeater;
    const candidates = [];
    for (let i = 0; i < widgetRepeater.count; i++) {
        const ldr = widgetRepeater.itemAt(i);
        if (!ldr || !ldr.active || !ldr.item || !ldr.item.visible || !ldr.item.isStackTop) continue;
        candidates.push({
            id: String(ldr.modelData.id),
            x: ldr.item.x, y: ldr.item.y, w: ldr.item.width, h: ldr.item.height
        });
    }
    root.stackDropTargetId = computeStackDropTarget(draggedWid, dragStack, gx, gy, gw, gh, candidates);
}

function refreshWidgetKeyboardFocus(root, ctx) {
    const widgetRepeater = ctx.widgetRepeater;
    const folderRepeater = ctx.folderRepeater;
    let wants = false;
    for (let i = 0; i < widgetRepeater.count; i++) {
        const loader = widgetRepeater.itemAt(i);
        if (loader && loader.item && loader.item.wantsKeyboardFocus) { wants = true; break; }
    }
    if (!wants) {
        for (let j = 0; j < folderRepeater.count; j++) {
            const fc = folderRepeater.itemAt(j);
            if (fc && fc.wantsKeyboardFocus) { wants = true; break; }
        }
    }
    root.anyWidgetWantsKeyboard = wants;
}

function releaseDesktopFocus(root, ctx) {
    const widgetRepeater = ctx.widgetRepeater;
    const folderRepeater = ctx.folderRepeater;
    root.menuOpen = false;
    if (root.selectedKeys.length > 0) root.clearSelection();
    for (let i = 0; i < widgetRepeater.count; i++) {
        const loader = widgetRepeater.itemAt(i);
        if (loader && loader.item && loader.item.releaseFocus) loader.item.releaseFocus();
    }
    for (let j = 0; j < folderRepeater.count; j++) {
        const fc = folderRepeater.itemAt(j);
        if (fc && fc.releaseFocus) fc.releaseFocus();
    }
    root.anyWidgetWantsKeyboard = false;
    root.suppressKeyboardFocus = true;
    ctx.focusCooldownTimer.restart();
}

function renormalizeZOrder(root, ctx) {
    const widgetRepeater = ctx.widgetRepeater;
    const folderRepeater = ctx.folderRepeater;
    const items = [];
    for (let i = 0; i < widgetRepeater.count; i++) {
        const ldr = widgetRepeater.itemAt(i);
        if (ldr) items.push(ldr);
    }
    for (let j = 0; j < folderRepeater.count; j++) {
        const fc = folderRepeater.itemAt(j);
        if (fc) items.push(fc);
    }
    items.sort((a, b) => (a.z || 0) - (b.z || 0));
    let nextZ = 10;
    for (let k = 0; k < items.length; k++) {
        if (items[k].z > 1) { items[k].z = nextZ; nextZ += 1; }
    }
    root.topZ = nextZ;
}

function bringToFront(root, ctx, item) {
    if (!item) return;
    if (root.topZ >= 5000) renormalizeZOrder(root, ctx);
    root.topZ += 1;
    item.z = root.topZ;
}

function applyWidgetConfig(root, ctx, item, cfg) {
    if (!item || !cfg || item.dragging || item.resizing || root.groupDragging) return;
    const rawX = Math.round(Number(cfg.x) || 0);
    const rawY = Math.round(Number(cfg.y) || 0);
    const effMinW = Math.max(96, Number(item.minWidth) || 215);
    const effMinH = Math.max(96, Number(item.minHeight) || 112);
    const effMaxW = Math.max(effMinW, Number(item.maxWidth) || 600);
    const effMaxH = Math.max(effMinH, Number(item.maxHeight) || 500);
    const targetW = Math.max(effMinW, Math.min(effMaxW, Number(cfg.width) || item.width));
    const targetH = Math.max(effMinH, Math.min(effMaxH, Number(cfg.height) || item.height));
    item.width = targetW;
    item.height = targetH;
    item.expanded = !!cfg.expanded;
    if (root.width >= 200 && root.height >= 200) {
        item.boundsWidth = root.width;
        item.boundsHeight = root.height;
        const clamped = item.clampPosition(rawX, rawY, targetW, targetH);
        item.x = clamped.x;
        item.y = clamped.y;
    } else {
        item.x = rawX;
        item.y = rawY;
    }
}
