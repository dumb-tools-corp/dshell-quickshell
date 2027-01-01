import QtQuick
import Quickshell.Io
import ".."

// Pinned desktop folder & file shortcut Repeater.
// Uses an incremental ListModel so adding, moving, or removing one folder never reloads siblings.
Repeater {
    id: folderRepeater

    required property var desktop

    // Persistent XDG-cached thumbnails for pinned desktop files via `dctl thumbnail`
    property var fileThumbCache: ({})
    property int _thumbRev: 0
    property string _lastThumbKey: ""
    property bool _thumbRefreshPending: false

    model: activeFoldersModel

    function findFolderConfig(fid) {
        const all = Array.isArray(Config.desktopFolders) ? Config.desktopFolders : [];
        for (let i = 0; i < all.length; i++) {
            if (all[i] && String(all[i].id || "") === fid) return all[i];
        }
        return null;
    }

    function syncActiveFolders() {
        if (!folderRepeater.desktop) return;
        const desired = {};
        const order = [];
        if (Config.desktopWidgetsEnabled) {
            const all = Array.isArray(Config.desktopFolders) ? Config.desktopFolders : [];
            for (let i = 0; i < all.length; i++) {
                const f = all[i];
                if (!f || !f.enabled) continue;
                const sc = String(f.screen || "");
                const onScreen = sc.length > 0 ? (sc === folderRepeater.desktop.screenName) : folderRepeater.desktop.isPrimaryScreen;
                if (!onScreen) continue;
                const id = String(f.id || "");
                if (id.length > 0 && !desired[id]) {
                    desired[id] = true;
                    order.push(id);
                }
            }
        }

        let removed = false;
        const present = {};
        for (let i = activeFoldersModel.count - 1; i >= 0; i--) {
            const id = String(activeFoldersModel.get(i).fid || "");
            if (!desired[id]) {
                activeFoldersModel.remove(i);
                removed = true;
            } else {
                present[id] = true;
            }
        }
        for (let i = 0; i < order.length; i++) {
            if (!present[order[i]]) activeFoldersModel.append({ fid: order[i] });
        }
        if (removed) Qt.callLater(gc);
        refreshFileThumbs();
    }

    function refreshFileThumbs() {
        const all = Array.isArray(Config.desktopFolders) ? Config.desktopFolders : [];
        const targets = [];
        for (let i = 0; i < all.length; i++) {
            const f = all[i];
            if (!f || !f.enabled || !f.isFile) continue;
            const sc = String(f.screen || "");
            const onScreen = sc.length > 0 ? (sc === folderRepeater.desktop.screenName) : folderRepeater.desktop.isPrimaryScreen;
            if (!onScreen) continue;
            const p = Config.expandHome(String(f.path || "").trim());
            if (p.length > 0 && targets.indexOf(p) < 0) targets.push(p);
        }
        if (targets.length === 0) {
            _lastThumbKey = "";
            return;
        }
        const key = targets.slice().sort().join("\n");
        if (key === _lastThumbKey) return;
        if (thumbProc.running) {
            _thumbRefreshPending = true;
            return;
        }
        _lastThumbKey = key;
        thumbProc.command = [Config.helperBin, "thumbnail", "--scale", "128"].concat(targets);
        thumbProc.running = true;
    }

    function syncDesktopDirectory() {
        if (!folderRepeater.desktop || !folderRepeater.desktop.isPrimaryScreen) return;
        if (!Config.isLoaded || !Config.desktopWidgetsEnabled) return;
        if (desktopDirProc.running) return;
        const desktopDir = Config.homeDir + "/Desktop";
        desktopDirProc.command = [Config.helperBin, "folder-peek", desktopDir, "200"];
        desktopDirProc.running = true;
    }

    Component.onCompleted: {
        syncActiveFolders();
        Qt.callLater(syncDesktopDirectory);
    }

    resources: [
        ListModel { id: activeFoldersModel },
        Process {
            id: desktopDirProc
            stdout: StdioCollector {
                onStreamFinished: {
                    try {
                        const obj = JSON.parse(String(text || "{}"));
                        if (obj && obj.ok && Array.isArray(obj.items)) {
                            const sName = folderRepeater.desktop ? folderRepeater.desktop.screenName : "";
                            Config.syncDesktopDirEntries(obj.items, sName);
                        }
                    } catch (e) {}
                }
            }
        },
        Timer {
            id: desktopDirSyncTimer
            interval: 4000
            repeat: true
            running: !!folderRepeater.desktop
                && folderRepeater.desktop.isPrimaryScreen
                && Config.isLoaded
                && Config.desktopWidgetsEnabled
                && !folderRepeater.desktop.widgetsPaused
            onTriggered: folderRepeater.syncDesktopDirectory()
        },
        Process {
            id: thumbProc
            stdout: StdioCollector {
                onStreamFinished: {
                    let parsed = null;
                    try { parsed = JSON.parse(String(text || "{}")); } catch (e) { return; }
                    const items = (parsed && Array.isArray(parsed.items)) ? parsed.items : [];
                    const next = Object.assign({}, folderRepeater.fileThumbCache || {});
                    let changed = false;
                    for (let i = 0; i < items.length; i++) {
                        const item = items[i];
                        if (!item) continue;
                        const src = String(item.path || "");
                        if (!src) continue;
                        const rawThumb = String(item.thumbPath || "");
                        const url = rawThumb.length > 0
                            ? (rawThumb.startsWith("file://") ? rawThumb : ("file://" + rawThumb))
                            : "";
                        if (next[src] !== url) {
                            next[src] = url;
                            changed = true;
                        }
                    }
                    if (changed) {
                        folderRepeater.fileThumbCache = next;
                        folderRepeater._thumbRev++;
                    }
                }
            }
            onRunningChanged: {
                if (!running && folderRepeater._thumbRefreshPending) {
                    folderRepeater._thumbRefreshPending = false;
                    Qt.callLater(() => folderRepeater.refreshFileThumbs());
                }
            }
        },
        Connections {
            target: Config
            function onDesktopWidgetsEnabledChanged() {
                folderRepeater.syncActiveFolders();
                if (Config.desktopWidgetsEnabled) folderRepeater.syncDesktopDirectory();
            }
            function onDesktopLayoutRevisionChanged() { folderRepeater.syncActiveFolders(); }
            function onDesktopFoldersChanged() { folderRepeater.syncActiveFolders(); }
            function onIsLoadedChanged() {
                folderRepeater.syncActiveFolders();
                if (Config.isLoaded) folderRepeater.syncDesktopDirectory();
            }
        },
        Connections {
            target: folderRepeater.desktop
            function onScreenNameChanged() { folderRepeater.syncActiveFolders(); }
        }
    ]

    delegate: FolderWidget {
        id: folderCard
        required property string fid
        readonly property var modelData: {
            const _rev = Config.desktopLayoutRevision;
            const _arr = Config.desktopFolders;
            return folderRepeater.findFolderConfig(fid) || ({ id: fid, enabled: false });
        }

        folderId: fid
        folderLabel: String(modelData.label || "Folder")
        rootPath: String(modelData.path || (Config.homeDir + "/Desktop"))
        folderIcon: String(modelData.icon || (modelData.isFile ? "file-text" : "folder"))
        folderColorKey: String(modelData.colorKey || "#4A90E2")
        isFile: !!modelData.isFile
        thumbnailUrl: {
            const _r = folderRepeater._thumbRev;
            if (!modelData.isFile) return "";
            const p = Config.expandHome(String(modelData.path || "").trim());
            return (folderRepeater.fileThumbCache && folderRepeater.fileThumbCache[p])
                ? String(folderRepeater.fileThumbCache[p])
                : "";
        }
        boundsWidth: folderRepeater.desktop.width
        boundsHeight: folderRepeater.desktop.height
        widgetPaused: folderRepeater.desktop.widgetsPaused
        selected: folderRepeater.desktop.selectedKeys.indexOf("f:" + folderId) >= 0
        adaptiveLightBg: {
            const e = folderRepeater.desktop.folderContrastEntry(folderId);
            return e ? !!e.isLight : !Theme.isDark;
        }
        adaptiveBusyBg: {
            const e = folderRepeater.desktop.folderContrastEntry(folderId);
            return !!(e && e.busy);
        }
        adaptiveSplitBg: {
            const e = folderRepeater.desktop.folderContrastEntry(folderId);
            return !!(e && e.split);
        }
        visible: !!modelData.enabled

        function syncFolder() {
            const desk = folderRepeater.desktop;
            if (!desk || !folderCard || !modelData) return;
            boundsWidth = desk.width;
            boundsHeight = desk.height;
            desk.applyWidgetConfig(folderCard, modelData);
            desk.scheduleFolderContrast(false);
        }

        Component.onCompleted: {
            syncFolder();
            Qt.callLater(syncFolder);
        }
        Component.onDestruction: Qt.callLater(gc)

        onModelDataChanged: syncFolder()

        Connections {
            target: folderRepeater.desktop
            function onWidthChanged() { folderCard.syncFolder(); }
            function onHeightChanged() { folderCard.syncFolder(); }
        }

        Connections {
            target: Config
            function onIsLoadedChanged() { folderCard.syncFolder(); }
        }

        Connections {
            target: ShellState
            function onDesktopSafeTopChanged() { folderCard.syncFolder(); }
            function onDesktopSafeBottomChanged() { folderCard.syncFolder(); }
            function onDesktopSafeLeftChanged() { folderCard.syncFolder(); }
            function onDesktopSafeRightChanged() { folderCard.syncFolder(); }
        }

        snapCallback: function (it, rx, ry, w, h) {
            return folderRepeater.desktop.computeSnap(it, rx, ry, w, h);
        }
        collisionCallback: function (it, rx, ry, w, h) {
            return folderRepeater.desktop.resolveItemPosition(it, rx, ry, w, h, true, true);
        }
        onDragEnded: folderRepeater.desktop.clearSnapGuides()
        onActivated: folderRepeater.desktop.bringToFront(folderCard)
        onSelectionToggled: folderRepeater.desktop.toggleKeySelection("f:" + folderCard.folderId)
        onGroupDragStarted: folderRepeater.desktop.beginGroupDrag()
        onGroupDragMoved: (dx, dy) => folderRepeater.desktop.moveGroupDrag("f:" + folderCard.folderId, dx, dy)
        onGroupDragEnded: folderRepeater.desktop.finishGroupDrag()
        onWantsKeyboardFocusChanged: folderRepeater.desktop.refreshWidgetKeyboardFocus()
        onCloseRequested: Config.updateDesktopFolder(folderCard.folderId, { enabled: false })
        onRemoveRequested: Config.removeDesktopFolder(folderCard.folderId)
        onGeometryCommitted: (gx, gy, gw, gh, gExp) => {
            const desk = folderRepeater.desktop;
            let fx = gx, fy = gy;
            if (desk && typeof desk.resolveItemPosition === "function") {
                const res = desk.resolveItemPosition(folderCard, gx, gy, gw, gh, true, true);
                if (res) {
                    fx = res.x;
                    fy = res.y;
                    folderCard.x = fx;
                    folderCard.y = fy;
                }
            }
            Config.updateDesktopFolder(folderCard.folderId, {
                x: fx, y: fy, width: gw, height: gh, expanded: gExp
            });
            if (desk) desk.scheduleFolderContrast(false);
        }
    }
}
