import QtQuick
import ".."

// Pinned desktop folder & file shortcut Repeater.
// Uses Repeater as the root so FolderWidget delegates remain direct children of
// Desktop's widgetsLayer (preserving exact sibling z-ordering with desktop widgets).
Repeater {
    id: folderRepeater

    required property var desktop

    model: {
        const _rev = Config.desktopLayoutRevision;
        if (!Config.desktopWidgetsEnabled || !folderRepeater.desktop) return [];
        const all = Array.isArray(Config.desktopFolders) ? Config.desktopFolders : [];
        return all.filter(f => {
            if (!f || !f.enabled) return false;
            const sc = String(f.screen || "");
            if (sc.length > 0) return sc === folderRepeater.desktop.screenName;
            return folderRepeater.desktop.isPrimaryScreen;
        });
    }

    delegate: FolderWidget {
        id: folderCard
        required property var modelData

        folderId: String(modelData.id || "folder")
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
