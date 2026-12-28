import QtQuick
import ".."

// Desktop widget Repeater mounting enabled SQLite-registered widgets via ExternalWidgetHost.
// Uses an incremental ListModel so adding or removing a single widget only mounts/destroys
// that widget's Loader without reloading any sibling widgets.
Repeater {
    id: widgetRepeater

    required property var desktop

    model: activeWidgetsModel

    function syncEnabledWidgetModels() {
        if (!Config.isLoaded || !widgetRepeater.desktop) return;
        const desired = {};
        const order = [];
        if (Config.desktopWidgetsEnabled) {
            const catalog = WidgetRegistry.approvedWidgets;
            for (let i = 0; i < catalog.length; i++) {
                const meta = catalog[i];
                const id = String(meta.id || "");
                if (!id) continue;
                const c = widgetRepeater.desktop.getScreenWidgetConfig(id);
                if (c && c.enabled) {
                    desired[id] = String(meta.qmlSha256 || "");
                    order.push(id);
                }
            }
        }

        // 1. Remove only disabled widgets or widgets whose QML hash changed.
        let removed = false;
        const present = {};
        for (let i = activeWidgetsModel.count - 1; i >= 0; i--) {
            const row = activeWidgetsModel.get(i);
            const id = String(row.widgetId || "");
            if (!desired.hasOwnProperty(id) || desired[id] !== String(row.sha || "")) {
                activeWidgetsModel.remove(i);
                removed = true;
            } else {
                present[id] = true;
            }
        }

        // 2. Append only newly enabled widgets; existing sibling Loaders stay untouched.
        for (let i = 0; i < order.length; i++) {
            const id = order[i];
            if (!present[id]) {
                activeWidgetsModel.append({ widgetId: id, sha: desired[id] });
            }
        }

        if (removed) Qt.callLater(gc);
    }

    Component.onCompleted: syncEnabledWidgetModels()

    resources: [
        ListModel { id: activeWidgetsModel },
        Connections {
            target: Config
            function onDesktopWidgetsEnabledChanged() { widgetRepeater.syncEnabledWidgetModels(); }
            function onDesktopLayoutRevisionChanged() { widgetRepeater.syncEnabledWidgetModels(); }
            function onIsLoadedChanged() { widgetRepeater.syncEnabledWidgetModels(); }
        },
        Connections {
            target: widgetRepeater.desktop
            function onScreenNameChanged() { widgetRepeater.syncEnabledWidgetModels(); }
        },
        Connections {
            target: WidgetRegistry
            function onRevisionChanged() { widgetRepeater.syncEnabledWidgetModels(); }
        }
    ]

    delegate: Loader {
        id: widgetLoader
        required property string widgetId
        readonly property var modelData: {
            const _r = WidgetRegistry.revision;
            return WidgetRegistry.byId(widgetId) || ({ id: widgetId });
        }
        readonly property var cfg: {
            const _rev = Config.desktopLayoutRevision;
            return widgetRepeater.desktop.getScreenWidgetConfig(widgetId);
        }

        readonly property bool isExternal: !!modelData.sourceUrl && String(modelData.sourceUrl).length > 0
        active: Config.desktopWidgetsEnabled && !!cfg.enabled && isExternal
        asynchronous: false
        source: active ? Qt.resolvedUrl("ExternalWidgetHost.qml") : ""

        function syncItem() {
            if (!item || !widgetRepeater.desktop) return;
            if (isExternal && item.widgetMeta !== undefined && (!item.widgetMeta || String(item.widgetMeta.id) !== widgetLoader.widgetId)) {
                item.widgetMeta = widgetLoader.modelData;
            }
            item.boundsWidth = widgetRepeater.desktop.width;
            item.boundsHeight = widgetRepeater.desktop.height;
            widgetRepeater.desktop.applyWidgetConfig(item, cfg);
        }

        onLoaded: {
            const desk = widgetRepeater.desktop;
            syncItem();
            const wid = widgetLoader.widgetId;
            item.selected = Qt.binding(function () { return desk.selectedKeys.indexOf("w:" + wid) >= 0; });
            item.stackDropTarget = Qt.binding(function () { return desk.stackDropTargetId === wid; });
            if (item.widgetPaused !== undefined) {
                item.widgetPaused = Qt.binding(function () { return desk.widgetsPaused; });
            }
            const initMap = Object.assign({}, desk._prevHasData);
            initMap[wid] = item.hasData !== false;
            desk._prevHasData = initMap;
            item.hasDataChanged.connect(function () {
                if (widgetLoader.item) desk.handleWidgetHydrationChange(wid, widgetLoader.item.hasData !== false);
            });

            item.snapCallback = function (it, rx, ry, w, h) {
                return desk.computeSnap(it, rx, ry, w, h);
            };
            item.singleDragMoved.connect(function (gx, gy, gw, gh) {
                desk.updateStackDropTarget(wid, gx, gy, gw, gh);
            });
            item.dragEnded.connect(function () {
                desk.clearSnapGuides();
                desk.stackDropTargetId = "";
            });
            item.activated.connect(function () { desk.bringToFront(widgetLoader); });
            item.selectionToggled.connect(function () { desk.toggleKeySelection("w:" + wid); });
            item.groupDragStarted.connect(function () { desk.beginGroupDrag(); });
            item.groupDragMoved.connect(function (dx, dy) { desk.moveGroupDrag("w:" + wid, dx, dy); });
            item.groupDragEnded.connect(function () { desk.finishGroupDrag(); });
            function syncActiveStackPosBeforeSwitch() {
                const it = widgetLoader.item;
                if (!it || !it.isStackTop || it.dragging || it.resizing || desk.groupDragging) return;
                const curCfg = widgetLoader.cfg;
                const liveX = Math.round(it.x);
                const liveY = Math.round(it.y);
                const savedX = Math.round(Number(curCfg.x) || 0);
                const savedY = Math.round(Number(curCfg.y) || 0);
                if (liveX !== savedX || liveY !== savedY) {
                    const targetW = Math.round(Number(curCfg.width) || it.width);
                    const targetH = Math.round(Number(curCfg.height) || it.height);
                    Config.updateStackGeometry(desk.screenName, wid, liveX, liveY, targetW, targetH, !!it.expanded);
                }
            }
            item.stackShuffleRequested.connect(function (delta) {
                const info = desk.findStackForWidgetOnScreen(wid);
                if (info) {
                    syncActiveStackPosBeforeSwitch();
                    const dirs = Object.assign({}, desk.stackSwitchDirs || {});
                    dirs[String(info.stack.id || "")] = (Number(delta) < 0) ? -1 : 1;
                    desk.stackSwitchDirs = dirs;
                    Config.shuffleStack(info.stack.id, delta);
                }
            });
            item.stackSelectRequested.connect(function (idx) {
                const info = desk.findStackForWidgetOnScreen(wid);
                if (info) {
                    syncActiveStackPosBeforeSwitch();
                    const curIdx = Number(info.stack.activeIndex) || 0;
                    const dirs = Object.assign({}, desk.stackSwitchDirs || {});
                    dirs[String(info.stack.id || "")] = (Number(idx) < curIdx) ? -1 : 1;
                    desk.stackSwitchDirs = dirs;
                    Config.setStackActiveIndex(info.stack.id, idx);
                }
            });
            item.stackUnstackRequested.connect(function () {
                desk.pushDesktopUndo("Unstack " + (widgetLoader.modelData.name || wid));
                if (Config.unstackWidget(desk.screenName, wid)) {
                    Notify.status("Unstacked " + (widgetLoader.modelData.name || wid));
                }
            });
            item.wantsKeyboardFocusChanged.connect(desk.refreshWidgetKeyboardFocus);
            item.contextMenuRequested.connect(function (gx, gy) {
                desk.openWidgetContextMenu(widgetLoader.item, gx, gy);
            });
            item.closeRequested.connect(function () {
                desk.pushDesktopUndo("Remove " + (widgetLoader.modelData.name || wid));
                Config.updateWidgetForScreen(desk.screenName, wid, { enabled: false });
            });
            item.geometryCommitted.connect(function (gx, gy, gw, gh, gExp) {
                const targetId = desk.stackDropTargetId;
                desk.stackDropTargetId = "";
                if (targetId.length > 0 && targetId !== wid) {
                    desk.pushDesktopUndo("Stack widgets");
                    const sid = Config.stackWidgets(desk.screenName, [targetId, wid], targetId);
                    if (sid) {
                        Qt.callLater(desk.reconcileStackHydration, sid);
                        Notify.status("Stacked widgets · click dots to shuffle");
                    }
                    return;
                }
                let fx = gx, fy = gy;
                if (typeof desk.resolveItemPosition === "function") {
                    const res = desk.resolveItemPosition(widgetLoader.item, gx, gy, gw, gh, false, true);
                    if (res) {
                        fx = res.x;
                        fy = res.y;
                        widgetLoader.item.x = fx;
                        widgetLoader.item.y = fy;
                    }
                }
                desk.pushDesktopUndo("Move " + (widgetLoader.modelData.name || wid));
                Config.updateStackGeometry(desk.screenName, wid, fx, fy, gw, gh, gExp);
            });
            desk.refreshWidgetKeyboardFocus();
            Qt.callLater(desk.reconcileStackHydration, "");
        }

        onActiveChanged: {
            if (!active && widgetRepeater.desktop) widgetRepeater.desktop.refreshWidgetKeyboardFocus();
        }

        onCfgChanged: syncItem()

        Connections {
            target: widgetRepeater.desktop
            function onWidthChanged() { widgetLoader.syncItem(); }
            function onHeightChanged() { widgetLoader.syncItem(); }
        }

        Connections {
            target: ShellState
            function onDesktopSafeTopChanged() { widgetLoader.syncItem(); }
            function onDesktopSafeBottomChanged() { widgetLoader.syncItem(); }
            function onDesktopSafeLeftChanged() { widgetLoader.syncItem(); }
            function onDesktopSafeRightChanged() { widgetLoader.syncItem(); }
        }
    }
}
