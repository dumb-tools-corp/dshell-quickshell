import QtQuick
import Quickshell.Io
import ".."

// Drag-and-drop overlay, visual drop hint, portal folder picker, and clipboard paste
// bridge for pinning non-destructive folder/file shortcuts onto the desktop.
Item {
    id: dropHandler

    required property var desktop

    anchors.fill: parent
    z: 99800

    property real pendingDropX: 200
    property real pendingDropY: 160

    function pinFoldersAt(entries, baseX, baseY) {
        if (!Array.isArray(entries) || entries.length === 0) return;
        if (!Config.desktopWidgetsEnabled) Config.set("desktopWidgetsEnabled", true);
        const desk = dropHandler.desktop;
        for (let i = 0; i < entries.length; i++) {
            const entry = entries[i];
            const isObj = (entry && typeof entry === "object");
            const p = String(isObj ? (entry.path || "") : (entry || "")).trim();
            const isFile = isObj ? !!entry.isFile : false;
            if (!p) continue;
            const col = i % 5;
            const row = Math.floor(i / 5);
            let tx = Math.max(ShellState.desktopSafeLeft, Math.min(desk.width - 96 - ShellState.desktopSafeRight, baseX + col * 108));
            let ty = Math.max(ShellState.desktopSafeTop, Math.min(desk.height - 102 - ShellState.desktopSafeBottom, baseY + row * 112));
            if (typeof desk.resolveItemPosition === "function") {
                const res = desk.resolveItemPosition(null, tx, ty, 96, 102, true, true);
                if (res) { tx = res.x; ty = res.y; }
            }
            const addedId = Config.addDesktopFolder(p, "", "", "", tx, ty, isFile, desk.screenName);
            if (addedId && desk.screenName) {
                const list = Array.isArray(Config.desktopFolders) ? Config.desktopFolders : [];
                let hasScreen = false;
                for (let k = 0; k < list.length; k++) {
                    if (list[k] && list[k].id === addedId) {
                        hasScreen = (String(list[k].screen || "") === desk.screenName);
                        break;
                    }
                }
                if (!hasScreen) Config.updateDesktopFolder(addedId, { screen: desk.screenName });
            }
        }
    }

    function openFolderPortal(xPos, yPos) {
        if (folderPortalProc.running) return;
        dropHandler.pendingDropX = xPos;
        dropHandler.pendingDropY = yPos;
        folderPortalProc.command = [Config.helperBin, "pick-folder"];
        folderPortalProc.running = true;
    }

    function pasteFolderFromClipboard(xPos, yPos) {
        if (clipFolderProc.running) return;
        dropHandler.pendingDropX = xPos;
        dropHandler.pendingDropY = yPos;
        clipFolderProc.command = [Config.helperBin, "clipboard-folders"];
        clipFolderProc.running = true;
    }

    function parseDroppedFolders(urls, rawText, xPos, yPos) {
        if (dropParseProc.running) return;
        const args = [Config.helperBin, "clipboard-folders", "--parse"];
        if (urls && urls.length > 0) {
            for (let i = 0; i < urls.length; i++) args.push(String(urls[i]));
        }
        if (rawText && String(rawText).trim().length > 0) {
            args.push(String(rawText));
        }
        if (args.length <= 3) return;
        dropHandler.pendingDropX = xPos;
        dropHandler.pendingDropY = yPos;
        dropParseProc.command = args;
        dropParseProc.running = true;
    }

    Process {
        id: folderPortalProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const obj = JSON.parse(String(text || "{}"));
                    if (Array.isArray(obj.paths) && obj.paths.length > 0) {
                        dropHandler.pinFoldersAt(obj.paths, dropHandler.pendingDropX, dropHandler.pendingDropY);
                    }
                } catch (e) {}
            }
        }
    }

    Process {
        id: clipFolderProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const obj = JSON.parse(String(text || "{}"));
                    const list = (Array.isArray(obj.items) && obj.items.length > 0) ? obj.items : obj.paths;
                    if (Array.isArray(list) && list.length > 0) {
                        dropHandler.pinFoldersAt(list, dropHandler.pendingDropX, dropHandler.pendingDropY);
                    } else {
                        Notify.status("No folder or file in clipboard to paste");
                    }
                } catch (e) {
                    Notify.status("No folder or file in clipboard to paste");
                }
            }
        }
    }

    Process {
        id: dropParseProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const obj = JSON.parse(String(text || "{}"));
                    const list = (Array.isArray(obj.items) && obj.items.length > 0) ? obj.items : obj.paths;
                    if (Array.isArray(list) && list.length > 0) {
                        dropHandler.pinFoldersAt(list, dropHandler.pendingDropX, dropHandler.pendingDropY);
                    } else {
                        Notify.status("Drop a folder or file to pin it to the desktop");
                    }
                } catch (e) {}
            }
        }
    }

    // Drag-and-drop folders from Nautilus / file managers onto the desktop as references (never moves files).
    DropArea {
        id: desktopDropArea
        anchors.fill: parent
        property bool activeDrag: false
        property real dragX: 0
        property real dragY: 0

        onEntered: (drag) => {
            if (drag.hasUrls || drag.hasText) {
                drag.accepted = true;
                drag.action = Qt.CopyAction;
                activeDrag = true;
                dragX = drag.x;
                dragY = drag.y;
            } else {
                drag.accepted = false;
            }
        }

        onPositionChanged: (drag) => {
            dragX = drag.x;
            dragY = drag.y;
        }

        onExited: activeDrag = false

        onDropped: (drop) => {
            activeDrag = false;
            drop.action = Qt.CopyAction;
            drop.accepted = true;
            dropHandler.parseDroppedFolders(drop.urls, drop.text, Math.round(drop.x - 48), Math.round(drop.y - 51));
        }
    }

    // Subtle visual drop indicator while dragging a folder over the desktop
    Rectangle {
        visible: desktopDropArea.activeDrag
        z: 50
        x: Math.max(16, Math.min(dropHandler.desktop.width - width - 16, desktopDropArea.dragX - width / 2))
        y: Math.max(Config.barHeight + Config.barMargin + 16, Math.min(dropHandler.desktop.height - height - 16, desktopDropArea.dragY - 46))
        width: dropHintRow.implicitWidth + 24
        height: 34
        radius: Theme.popupRadius
        color: Theme.alpha(Theme.surface, 0.94)
        border.width: 1
        border.color: Theme.primary

        Row {
            id: dropHintRow
            anchors.centerIn: parent
            spacing: 8
            Text { text: Theme.icon("󰉋"); color: Theme.primary; font.family: Theme.iconFontFor("󰉋"); font.pixelSize: Theme.sf(14) }
            Text { text: "Drop to pin to desktop"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true }
        }
    }
}
