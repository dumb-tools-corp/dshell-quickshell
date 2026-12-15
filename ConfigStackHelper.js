.pragma library
.import "DesktopLayoutConfig.js" as DesktopLayout
.import "ConfigDesktopHelper.js" as DesktopHelper

// Stackable desktop widget helpers for Config.qml.
// Every function takes the Config singleton (`root`) as its first argument.

// ---- Stackable Desktop Widgets ----
function findStackForWidget(root, widgetId, screenName) {
    return DesktopLayout.findStackForWidget(root.desktopWidgetStacks, widgetId, screenName);
}

function pruneWidgetsFromStacks(root, widgetIds, silent, screenName) {
    const res = DesktopLayout.pruneWidgetsFromStacks(root.desktopWidgetStacks, widgetIds, screenName);
    if (res.changed) {
        root.desktopWidgetStacks = res.stacks;
        if (!silent) {
            root.desktopLayoutRevision++;
            root.save();
        }
    }
    return res.changed;
}

// Combines 2+ widgets (or merges existing stacks) into a single stack aligned to anchorId's geometry.
function stackWidgets(root, screenName, widgetIds, anchorId) {
    const res = DesktopLayout.computeStackWidgets(screenName, widgetIds, anchorId, DesktopHelper.desktopState(root));
    if (!res) return "";
    root.desktopWidgetStacks = res.stacks;
    DesktopHelper.batchUpdateDesktopItems(root, String(screenName || ""), res.patches, []);
    return res.id;
}

function setStackActiveIndex(root, stackId, nextIndex, persist) {
    const res = DesktopLayout.setStackActiveIndex(root.desktopWidgetStacks, stackId, nextIndex);
    if (res.changed) {
        root.desktopWidgetStacks = res.stacks;
        if (persist !== false) root.save();
    }
}

function shuffleStack(root, stackId, delta) {
    const sid = String(stackId || "");
    const prev = Array.isArray(root.desktopWidgetStacks) ? root.desktopWidgetStacks : [];
    for (let i = 0; i < prev.length; i++) {
        if (prev[i] && String(prev[i].id) === sid && Array.isArray(prev[i].members) && prev[i].members.length > 1) {
            const cur = Number(prev[i].activeIndex) || 0;
            setStackActiveIndex(root, sid, cur + (Number(delta) || 1));
            return;
        }
    }
}

function unstackWidget(root, screenName, widgetId) {
    const wid = String(widgetId || "");
    const sName = String(screenName || "");
    const info = findStackForWidget(root, wid, sName);
    if (!info) return false;
    const curCfg = sName.length > 0 ? DesktopHelper.getWidgetConfigForScreen(root, sName, wid) : DesktopHelper.getWidgetConfig(root, wid);
    pruneWidgetsFromStacks(root, [wid], true, sName);
    const w = Math.max(215, Math.round(Number(curCfg.width) || 215));
    const nx = Math.round(Number(curCfg.x) || 36) + w + 14;
    DesktopHelper.batchUpdateDesktopItems(root, sName, [{
        id: wid,
        patch: { x: nx, y: Math.round(Number(curCfg.y) || 84) }
    }], []);
    return true;
}

function updateStackGeometry(root, screenName, widgetId, gx, gy, gw, gh, gExpanded) {
    const sName = String(screenName || "");
    const info = findStackForWidget(root, widgetId, sName);
    if (!info) {
        DesktopHelper.updateWidgetForScreen(root, sName, widgetId, {
            x: gx, y: gy, width: gw, height: gh, expanded: gExpanded
        });
        return;
    }
    const patches = [];
    for (let i = 0; i < info.stack.members.length; i++) {
        patches.push({
            id: String(info.stack.members[i]),
            patch: { x: gx, y: gy, width: gw, height: gh, expanded: !!gExpanded }
        });
    }
    DesktopHelper.batchUpdateDesktopItems(root, sName, patches, []);
}

function unstackAll(root, screenName) {
    const sName = String(screenName || "");
    const prev = Array.isArray(root.desktopWidgetStacks) ? root.desktopWidgetStacks : [];
    if (prev.length === 0) return false;
    const patches = [];
    const remaining = [];
    for (let i = 0; i < prev.length; i++) {
        const st = prev[i];
        if (!st || !Array.isArray(st.members)) continue;
        const stScreen = st.screen ? String(st.screen) : "";
        if (sName.length > 0 && stScreen.length > 0 && stScreen !== sName) {
            remaining.push(st);
            continue;
        }
        for (let m = 1; m < st.members.length; m++) {
            const wid = String(st.members[m]);
            const c = sName.length > 0 ? DesktopHelper.getWidgetConfigForScreen(root, sName, wid) : DesktopHelper.getWidgetConfig(root, wid);
            patches.push({
                id: wid,
                patch: { x: Math.round(Number(c.x) || 36) + m * (Math.max(215, Number(c.width) || 215) + 12) }
            });
        }
    }
    root.desktopWidgetStacks = remaining;
    if (patches.length > 0) {
        DesktopHelper.batchUpdateDesktopItems(root, sName, patches, []);
    } else {
        root.desktopLayoutRevision++;
        root.save();
    }
    return true;
}

function equalizeAllStacks(root, screenName) {
    const sName = String(screenName || "");
    const prev = Array.isArray(root.desktopWidgetStacks) ? root.desktopWidgetStacks : [];
    if (prev.length === 0) return false;
    const patches = [];
    for (let i = 0; i < prev.length; i++) {
        const st = prev[i];
        if (!st || !Array.isArray(st.members) || st.members.length < 2) continue;
        const stScreen = st.screen ? String(st.screen) : "";
        if (sName.length > 0 && stScreen.length > 0 && stScreen !== sName) continue;
        const activeIdx = Math.max(0, Math.min(st.members.length - 1, Number(st.activeIndex) || 0));
        const anchor = String(st.members[activeIdx]);
        const c = sName.length > 0 ? DesktopHelper.getWidgetConfigForScreen(root, sName, anchor) : DesktopHelper.getWidgetConfig(root, anchor);
        const w = Math.max(215, Math.round(Number(c.width) || 215));
        const h = Math.max(112, Math.round(Number(c.height) || 112));
        for (let m = 0; m < st.members.length; m++) {
            patches.push({
                id: String(st.members[m]),
                patch: { x: Math.round(Number(c.x) || 36), y: Math.round(Number(c.y) || 84), width: w, height: h, expanded: !!c.expanded }
            });
        }
    }
    if (patches.length > 0) DesktopHelper.batchUpdateDesktopItems(root, sName, patches, []);
    return patches.length > 0;
}
