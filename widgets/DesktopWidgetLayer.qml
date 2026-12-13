import QtQuick
import ".."

// Desktop widget Repeater mounting enabled SQLite-registered widgets via ExternalWidgetHost.
// Uses Repeater as the root so instantiated Loader delegates remain direct children of
// Desktop's widgetsLayer (preserving exact sibling z-ordering with desktop folders).
Repeater {
    id: widgetRepeater

    required property var desktop

    // Track only enabled widget descriptors so disabled catalog entries create zero Loader objects.
    // Reassigned ONLY when the enabled ID set actually changes (never during drag/resize commits).
    property var enabledWidgetModels: []
    property string _enabledWidgetSig: ""

    model: enabledWidgetModels

    function syncEnabledWidgetModels() {
        if (!Config.isLoaded || !widgetRepeater.desktop) return;
        const list = [];
        const ids = [];
        if (Config.desktopWidgetsEnabled) {
            const catalog = WidgetRegistry.approvedWidgets;
            for (let i = 0; i < catalog.length; i++) {
                const meta = catalog[i];
                const c = widgetRepeater.desktop.getScreenWidgetConfig(meta.id);
                if (c && c.enabled) {
                    list.push(meta);
                    ids.push(meta.id + ":" + (meta.qmlSha256 || ""));
                }
            }
        }
        const sig = ids.join(",");
        if (sig !== widgetRepeater._enabledWidgetSig) {
            const prevCount = widgetRepeater.enabledWidgetModels.length;
            widgetRepeater._enabledWidgetSig = sig;
            widgetRepeater.enabledWidgetModels = list;
            if (list.length < prevCount) Qt.callLater(gc);
        }
    }

    Component.onCompleted: syncEnabledWidgetModels()

    resources: [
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
        required property var modelData
        readonly property var cfg: {
            const _rev = Config.desktopLayoutRevision;
            return widgetRepeater.desktop.getScreenWidgetConfig(modelData.id);
        }

        readonly property bool isExternal: !!modelData.sourceUrl && String(modelData.sourceUrl).length > 0
        active: Config.desktopWidgetsEnabled && !!cfg.enabled && isExternal
        asynchronous: false
        source: active ? Qt.resolvedUrl("ExternalWidgetHost.qml") : ""

        function syncItem() {
            if (!item || !widgetRepeater.desktop) return;
            if (isExternal && item.widgetMeta !== undefined) {
                item.widgetMeta = widgetLoader.modelData;
            }
            item.boundsWidth = widgetRepeater.desktop.width;
            item.boundsHeight = widgetRepeater.desktop.height;
            widgetRepeater.desktop.applyWidgetConfig(item, cfg);
        }

        onLoaded: {
            const desk = widgetRepeater.desktop;
            syncItem();
            const wid = String(widgetLoader.modelData.id);
            item.selected = Qt.binding(function () { return desk.selectedKeys.indexOf("w:" + wid) >= 0; });
            item.stackDropTarget = Qt.binding(function () { return desk.stackDropTargetId === wid; });
            if (item.widgetPaused !== undefined) {
                item.widgetPaused = Qt.binding(function () { return desk.widgetsPaused; });
            }
            // Record initial hydration state and watch for transitions (false -> true promotes to top of stack)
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
            item.dragEnded.connect(desk.clearSnapGuides);
            item.activated.connect(function () { desk.bringToFront(widgetLoader); });
            item.selectionToggled.connect(function () { desk.toggleKeySelection("w:" + wid); });
            item.groupDragStarted.connect(function () { desk.beginGroupDrag(); });
            item.groupDragMoved.connect(function (dx, dy) { desk.moveGroupDrag("w:" + wid, dx, dy); });
            item.groupDragEnded.connect(function () { desk.finishGroupDrag(); });
            item.stackShuffleRequested.connect(function (delta) {
                const info = desk.findStackForWidgetOnScreen(wid);
                if (info) Config.shuffleStack(info.stack.id, delta);
            });
            item.stackSelectRequested.connect(function (idx) {
                const info = desk.findStackForWidgetOnScreen(wid);
                if (info) Config.setStackActiveIndex(info.stack.id, idx);
            });
            item.stackUnstackRequested.connect(function () {
                desk.pushDesktopUndo("Unstack " + (widgetLoader.modelData.name || wid));
                if (Config.unstackWidget(desk.screenName, wid)) {
                    Notify.status("Unstacked " + (widgetLoader.modelData.name || wid));
                }
            });
            item.wantsKeyboardFocusChanged.connect(desk.refreshWidgetKeyboardFocus);
            item.closeRequested.connect(function () {
                desk.pushDesktopUndo("Hide " + (widgetLoader.modelData.name || wid));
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
                desk.pushDesktopUndo("Move " + (widgetLoader.modelData.name || wid));
                Config.updateStackGeometry(desk.screenName, wid, gx, gy, gw, gh, gExp);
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
    }
}
