import QtQuick
import ".."

// Pinned desktop folder & file shortcut Repeater.
// Uses an incremental ListModel so adding, moving, or removing one folder never reloads siblings.
Repeater {
    id: folderRepeater

    required property var desktop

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
    }

    Component.onCompleted: syncActiveFolders()

    resources: [
        ListModel { id: activeFoldersModel },
        Connections {
            target: Config
            function onDesktopWidgetsEnabledChanged() { folderRepeater.syncActiveFolders(); }
            function onDesktopLayoutRevisionChanged() { folderRepeater.syncActiveFolders(); }
            function onDesktopFoldersChanged() { folderRepeater.syncActiveFolders(); }
            function onIsLoadedChanged() { folderRepeater.syncActiveFolders(); }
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
        folderIcon: String(modelData.icon || (modelData.isFile ? "󰈔" : "󰉋"))
        folderColorKey: String(modelData.colorKey || "#4A90E2")
        isFile: !!modelData.isFile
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

        snapCallback: function (it, rx, ry, w, h) {
            return folderRepeater.desktop.computeSnap(it, rx, ry, w, h);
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
            Config.updateDesktopFolder(folderCard.folderId, {
                x: gx, y: gy, width: gw, height: gh, expanded: gExp
            });
            if (desk) desk.scheduleFolderContrast(false);
        }
    }
}
