import QtQuick
import Quickshell
import Quickshell.Io
import "WidgetCatalog.js" as Catalog
import "WidgetUtils.js" as WidgetUtils
import "DesktopEntityModel.js" as EntityModel
import ".."

// OS-style Desktop Folder reference icon:
// - Points to any directory on disk without moving or modifying it
// - Supports custom colors (16 presets + any #RRGGBB hex), custom icons (24 presets + any glyph/emoji), and custom labels
// - Drag anywhere on the desktop to reposition
// - Left-click opens the folder in the native file manager (nautilus / xdg-open)
// - Middle-click (or Customizer Peek button) opens a Quick-Peek popover of recent files
// - Right-click opens an inline customizer popover (label, icon, color, open, hide, remove reference)
Item {
    id: root

    property string folderId: "folder-desktop"
    property string rootPath: Config.homeDir + "/Desktop"
    property string folderLabel: "Desktop"
    property string folderIcon: "folder"
    readonly property string resolvedFolderIcon: Theme.icon(folderIcon)
    readonly property bool folderIconUsesLucideFont: resolvedFolderIcon !== String(folderIcon || "").trim()
    property string folderColorKey: "#4A90E2"
    property bool isFile: false
    property string thumbnailUrl: ""

    readonly property var entity: EntityModel.classifyDesktopEntry(root.isFile, root.rootPath, root.desktopEntry)
    readonly property bool isDesktopFile: root.entity.isDesktopApp
    property var desktopEntry: null
    readonly property string displayLabel: (root.isDesktopFile && root.desktopEntry && root.desktopEntry.name)
        ? String(root.desktopEntry.name)
        : root.folderLabel
    readonly property string desktopIconUrl: {
        if (!root.isDesktopFile || !root.desktopEntry || !root.desktopEntry.icon) return "";
        const ic = String(root.desktopEntry.icon || "").trim();
        if (!ic) return "";
        if (ic.charAt(0) === "/") return "file://" + ic;
        const resolved = Quickshell.iconPath(ic, true);
        return resolved ? String(resolved) : "";
    }

    FileView {
        id: desktopEntryView
        path: root.isDesktopFile ? Config.expandHome(root.rootPath) : ""
        watchChanges: root.isDesktopFile
        printErrors: false
        onLoaded: {
            const parsed = WidgetUtils.parseDesktopEntry(text());
            root.desktopEntry = parsed && parsed.valid ? parsed : null;
        }
        onFileChanged: reload()
    }

    property real boundsWidth: parent ? parent.width : 1920
    property real boundsHeight: parent ? parent.height : 1080
    property int edgeMargin: Math.max(8, Theme.popupGapLeft)
    property int leftSafeMargin: ShellState.desktopSafeLeft
    property int rightSafeMargin: ShellState.desktopSafeRight
    property int topSafeMargin: ShellState.desktopSafeTop
    property int bottomSafeMargin: ShellState.desktopSafeBottom

    property int minWidth: 96
    property int minHeight: 102
    property int maxWidth: 96
    property int maxHeight: 102
    property bool expanded: false
    property bool dragging: false
    property bool resizing: false
    property bool selected: false
    property bool widgetPaused: false
    property bool customizerOpen: false
    property bool fileMenuOpen: false
    property bool peekOpen: false
    property bool peekLoading: false
    property var peekEntries: []
    property int peekTotalCount: 0
    property bool adaptiveLightBg: !Theme.isDark
    property bool adaptiveBusyBg: false
    property bool adaptiveSplitBg: false
    property var snapCallback: null
    property var collisionCallback: null

    readonly property bool wantsKeyboardFocus: root.customizerOpen || root.fileMenuOpen || root.peekOpen

    signal activated()
    signal closeRequested()
    signal removeRequested()
    signal selectionToggled(bool additive)
    signal groupDragStarted()
    signal groupDragMoved(real dx, real dy)
    signal groupDragEnded()
    signal geometryCommitted(real gx, real gy, real gw, real gh, bool gExpanded)
    signal dragEnded()

    width: 96
    height: 102

    // Wallpaper-independent fixed folder color (supports any #RGB / #RRGGBB hex).
    readonly property color accentColor: Catalog.resolveFolderColor(folderColorKey)
    readonly property color glyphOnFolder: (accentColor.r * 0.299 + accentColor.g * 0.587 + accentColor.b * 0.114) > 0.65
        ? "#111318"
        : "#FFFFFF"

    function releaseFocus() {
        root.customizerOpen = false;
        root.fileMenuOpen = false;
        root.peekOpen = false;
    }

    function toggleQuickPeek() {
        if (root.isFile) {
            const p = Config.expandHome(root.rootPath);
            const idx = p.lastIndexOf("/");
            const parentDir = idx > 0 ? p.slice(0, idx) : "/";
            Quickshell.execDetached(WidgetUtils.fileManagerLaunchCmd(parentDir));
            return;
        }
        if (root.peekOpen) {
            root.peekOpen = false;
            return;
        }
        root.customizerOpen = false;
        root.peekOpen = true;
        root.refreshQuickPeek();
    }

    function refreshQuickPeek() {
        const p = Config.expandHome(root.rootPath);
        if (!p) return;
        root.peekLoading = true;
        if (peekProc.running) peekProc.running = false;
        peekProc.command = [Config.helperBin, "folder-peek", p, "8"];
        peekProc.running = true;
    }

    function peekGlyph(item) {
        if (!item) return "file-text";
        if (item.isDir) return "folder";
        const name = String(item.name || "").toLowerCase();
        const dot = name.lastIndexOf(".");
        const ext = dot >= 0 ? name.slice(dot + 1) : "";
        if (["png", "jpg", "jpeg", "webp", "gif", "svg", "avif"].indexOf(ext) !== -1) return "image";
        if (["mp4", "mkv", "webm", "mov", "avi"].indexOf(ext) !== -1) return "film";
        if (["mp3", "flac", "wav", "ogg", "m4a"].indexOf(ext) !== -1) return "music";
        if (ext === "pdf") return "file-text";
        if (["zip", "tar", "gz", "xz", "7z", "rar", "zst"].indexOf(ext) !== -1) return "folder-archive";
        if (["py", "js", "ts", "qml", "lua", "rs", "go", "c", "cpp", "h", "sh", "json", "toml", "yaml", "yml", "md"].indexOf(ext) !== -1) return "code";
        return "file-text";
    }

    function openPeekEntry(item) {
        if (!item || !item.path) return;
        root.peekOpen = false;
        Quickshell.execDetached([
            "systemd-run", "--user", "--scope", "--slice=app.slice", "--collect", "--",
            "env",
            "-u", "QT_QUICK_BACKEND",
            "-u", "QSG_RENDER_LOOP",
            "-u", "QT_LOGGING_RULES",
            "-u", "MALLOC_CONF",
            "-u", "MALLOC_TRIM_THRESHOLD_",
            "-u", "MEMORY_PRESSURE_WATCH",
            "-u", "MEMORY_PRESSURE_WRITE",
            "--",
            "sh", "-c",
            'if command -v gio >/dev/null 2>&1; then exec gio open -- "$1"; else exec xdg-open "$1"; fi',
            "_", String(item.path)
        ]);
    }

    function copyPeekPath(item) {
        if (!item || !item.path) return;
        Quickshell.execDetached(["wl-copy", "--", String(item.path)]);
        Notify.status("Copied path: " + String(item.name || item.path));
    }

    Process {
        id: peekProc
        stdout: StdioCollector {
            onStreamFinished: {
                root.peekLoading = false;
                try {
                    const res = JSON.parse(text);
                    root.peekTotalCount = Number(res.total) || 0;
                    root.peekEntries = Array.isArray(res.items) ? res.items : [];
                } catch (e) {
                    root.peekTotalCount = 0;
                    root.peekEntries = [];
                }
            }
        }
    }

    function applyHexColor(raw) {
        let s = String(raw || "").trim();
        if (s.length > 0 && s.charAt(0) !== "#") s = "#" + s;
        if (/^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6})$/.test(s)) {
            Config.updateDesktopFolder(root.folderId, { colorKey: s.toUpperCase() });
            return true;
        }
        return false;
    }

    function applyCustomGlyph(raw) {
        const g = String(raw || "").trim();
        if (g.length > 0) {
            Config.updateDesktopFolder(root.folderId, { icon: g });
            return true;
        }
        return false;
    }

    function applyCustomLabel(raw) {
        const lbl = String(raw || "").trim();
        if (lbl.length > 0 && lbl !== root.folderLabel) {
            Config.updateDesktopFolder(root.folderId, { label: lbl });
        }
    }

    function clampPosition(nx, ny, nw, nh) {
        if (!root.boundsWidth || root.boundsWidth < 200 || !root.boundsHeight || root.boundsHeight < 200) {
            return { x: Math.round(Number(nx) || 0), y: Math.round(Number(ny) || 0) };
        }
        const bw = root.boundsWidth;
        const bh = root.boundsHeight;
        const cx = Math.max(root.leftSafeMargin, Math.min(nx, bw - nw - root.rightSafeMargin));
        const cy = Math.max(root.topSafeMargin, Math.min(ny, bh - nh - root.bottomSafeMargin));
        return { x: Math.round(cx), y: Math.round(cy) };
    }

    function launchDesktopExec(execStr) {
        const p = Config.expandHome(root.rootPath);
        const de = root.desktopEntry || {};
        const argv = WidgetUtils.parseDesktopExecArgs(execStr, p, de.name || root.folderLabel, de.icon || "");
        if (argv.length === 0) return false;
        const finalArgv = de.terminal
            ? WidgetUtils.terminalExecArgs(Config.terminalCmd, argv)
            : argv;
        const cmd = ["systemd-run", "--user", "--scope", "--slice=app.slice", "--collect"];
        if (de.workDir && String(de.workDir).length > 0) {
            cmd.push("--working-directory=" + Config.expandHome(String(de.workDir)));
        }
        cmd.push(
            "--",
            "env",
            "-u", "QT_QUICK_BACKEND",
            "-u", "QSG_RENDER_LOOP",
            "-u", "QT_LOGGING_RULES",
            "-u", "MALLOC_CONF",
            "-u", "MALLOC_TRIM_THRESHOLD_",
            "-u", "MEMORY_PRESSURE_WATCH",
            "-u", "MEMORY_PRESSURE_WRITE",
            "--"
        );
        Quickshell.execDetached(cmd.concat(finalArgv));
        return true;
    }

    function openInFileManager() {
        const p = Config.expandHome(root.rootPath);
        if (root.isDesktopFile && root.desktopEntry && root.desktopEntry.valid) {
            const de = root.desktopEntry;
            if ((de.type === "Link" || de.type === "Directory") && de.url) {
                Quickshell.execDetached([
                    "systemd-run", "--user", "--scope", "--slice=app.slice", "--collect", "--",
                    "env",
                    "-u", "QT_QUICK_BACKEND",
                    "-u", "QSG_RENDER_LOOP",
                    "-u", "QT_LOGGING_RULES",
                    "--",
                    "sh", "-c",
                    'if command -v gio >/dev/null 2>&1; then exec gio open -- "$1"; else exec xdg-open "$1"; fi',
                    "_", String(de.url)
                ]);
                return;
            }
            if (de.exec && root.launchDesktopExec(de.exec)) return;
        }
        if (root.isFile) {
            const isDesktopEntry = /\.desktop$/i.test(p);
            Quickshell.execDetached([
                "systemd-run", "--user", "--scope", "--slice=app.slice", "--collect", "--",
                "env",
                "-u", "QT_QUICK_BACKEND",
                "-u", "QSG_RENDER_LOOP",
                "-u", "QT_LOGGING_RULES",
                "-u", "MALLOC_CONF",
                "-u", "MALLOC_TRIM_THRESHOLD_",
                "-u", "MEMORY_PRESSURE_WATCH",
                "-u", "MEMORY_PRESSURE_WRITE",
                "--",
                "sh", "-c",
                isDesktopEntry
                    ? 'if command -v gio >/dev/null 2>&1; then exec gio launch "$1"; else exec xdg-open "$1"; fi'
                    : 'if command -v gio >/dev/null 2>&1; then exec gio open -- "$1"; else exec xdg-open "$1"; fi',
                "_", p
            ]);
            return;
        }
        Quickshell.execDetached(WidgetUtils.fileManagerLaunchCmd(p));
    }

    // Hover / selection highlight tile (transparent background so folder text never gets a backdrop)
    Rectangle {
        id: tileBg
        anchors.fill: parent
        radius: Theme.windowRounding
        color: root.selected ? Theme.alpha(Theme.primary, 0.16) : "transparent"
        border.width: root.selected ? 2 : ((iconHover.hovered || root.dragging || root.customizerOpen || root.fileMenuOpen || root.peekOpen) ? 1 : 0)
        border.color: root.selected ? Theme.primary
            : (root.dragging || root.customizerOpen || root.fileMenuOpen || root.peekOpen
                ? (root.isFile ? Theme.primary : root.accentColor)
                : Theme.alpha(Theme.outline, 0.75))

        Behavior on border.color { ColorAnimation { duration: 110 } }

        Column {
            anchors.centerIn: parent
            spacing: 5
            width: parent.width - 10

            // OS-style layered folder silhouette (directories), parsed .desktop app icon, or real file thumbnail
            FolderIconSilhouette {
                anchors.horizontalCenter: parent.horizontalCenter
                isFile: root.isFile
                accentColor: root.accentColor
                glyphOnFolder: root.glyphOnFolder
                folderIcon: root.folderIcon
                thumbnailUrl: root.thumbnailUrl
                appIconUrl: root.desktopIconUrl
            }

            // Adaptive desktop label directly on the wallpaper (contrasts with pixels behind this folder)
            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width
                readonly property bool smartOn: Config.folderSmartContrast
                readonly property bool showScrim: smartOn && root.adaptiveSplitBg
                height: labelText.implicitHeight + (showScrim ? 4 : 0)

                // Subtle scrim pill ONLY when smart contrast is enabled and label straddles a stark dark/light seam
                Rectangle {
                    visible: parent.showScrim
                    anchors.centerIn: parent
                    width: Math.min(parent.width, labelText.implicitWidth + 10)
                    height: parent.height
                    radius: Theme.windowRounding
                    color: Theme.isDark ? Qt.rgba(0.05, 0.05, 0.08, 0.74) : Qt.rgba(0.97, 0.97, 0.99, 0.82)
                    border.width: 1
                    border.color: Theme.isDark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.14)
                    Behavior on color { ColorAnimation { duration: 180 } }
                }

                Text {
                    id: labelText
                    anchors.centerIn: parent
                    width: parent.width - (parent.showScrim ? 8 : 0)
                    text: root.displayLabel
                    elide: Text.ElideRight
                    horizontalAlignment: Text.AlignHCenter
                    readonly property bool useDarkInk: parent.showScrim ? !Theme.isDark : root.adaptiveLightBg
                    color: parent.smartOn ? (useDarkInk ? "#101016" : "#f8f8fc") : Theme.foreground
                    style: Text.Normal
                    font.family: Theme.widgetFontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                    Behavior on color { ColorAnimation { duration: 180 } }
                }
            }
        }
    }

    HoverHandler {
        id: iconHover
        cursorShape: root.dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor
    }

    // F2 rename shortcut when this desktop folder is selected (folders only)
    Shortcut {
        sequence: "F2"
        enabled: !root.isFile && root.selected && !root.customizerOpen && !root.peekOpen
        onActivated: root.customizerOpen = true
    }

    // Drag-and-drop files onto a pinned desktop folder to move them directly into that directory
    DropArea {
        id: folderDropArea
        anchors.fill: parent
        enabled: !root.isFile
        keys: ["text/uri-list"]
        onDropped: (drop) => {
            if (!drop || !drop.hasUrls || drop.urls.length === 0) return;
            const dest = Config.expandHome(root.rootPath);
            if (!dest) return;
            const paths = [];
            for (let i = 0; i < drop.urls.length; i++) {
                let u = String(drop.urls[i] || "");
                if (u.indexOf("file://") === 0) u = decodeURIComponent(u.slice(7));
                if (u.length > 0 && u !== dest) paths.push(u);
            }
            if (paths.length === 0) return;
            Quickshell.execDetached(["sh", "-c", "dest=\"$1\"; shift; mv -n -- \"$@\" \"$dest/\"", "_", dest].concat(paths));
            Notify.status("Moved " + paths.length + " item" + (paths.length === 1 ? "" : "s") + " into " + root.folderLabel);
            drop.acceptProposedAction();
        }
    }

    Rectangle {
        visible: folderDropArea.containsDrag
        anchors.fill: parent
        color: Theme.alpha(Theme.primary, 0.16)
        border.width: 2
        border.color: Theme.primary
        z: 40
    }

    // Left-click = open; drag = reposition; middle-click = Quick Peek (or parent folder); right-click = folder customizer OR native file menu
    MouseArea {
        id: folderMouse
        anchors.fill: parent
        preventStealing: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        property real pressX: 0
        property real pressY: 0
        property real startX: 0
        property real startY: 0
        property bool moved: false
        property bool toggledOnly: false

        onPressed: (mouse) => {
            root.activated();
            toggledOnly = false;
            if (mouse.button === Qt.MiddleButton) {
                root.toggleQuickPeek();
                return;
            }
            if (mouse.button === Qt.RightButton) {
                root.peekOpen = false;
                if (root.isFile) {
                    root.customizerOpen = false;
                    root.fileMenuOpen = !root.fileMenuOpen;
                } else {
                    root.fileMenuOpen = false;
                    root.customizerOpen = !root.customizerOpen;
                }
                return;
            }
            if ((mouse.modifiers & Qt.ShiftModifier) || (mouse.modifiers & Qt.ControlModifier)) {
                toggledOnly = true;
                root.selectionToggled(true);
                return;
            }
            root.customizerOpen = false;
            root.fileMenuOpen = false;
            root.peekOpen = false;
            const pt = mapToItem(root.parent, mouse.x, mouse.y);
            pressX = pt.x;
            pressY = pt.y;
            startX = root.x;
            startY = root.y;
            moved = false;
            if (root.selected) root.groupDragStarted();
        }

        onPositionChanged: (mouse) => {
            if (toggledOnly || !(mouse.buttons & Qt.LeftButton)) return;
            const pt = mapToItem(root.parent, mouse.x, mouse.y);
            const dx = pt.x - pressX;
            const dy = pt.y - pressY;
            if (!moved && (Math.abs(dx) > 5 || Math.abs(dy) > 5)) {
                moved = true;
                root.dragging = true;
            }
            if (moved) {
                let tx = startX + dx;
                let ty = startY + dy;
                if (!(mouse.modifiers & Qt.AltModifier) && Config.desktopGridSnap && typeof root.snapCallback === "function") {
                    const snapped = root.snapCallback(root, tx, ty, root.width, root.height);
                    if (snapped) {
                        tx = snapped.x;
                        ty = snapped.y;
                    }
                }
                const c = root.clampPosition(tx, ty, root.width, root.height);
                root.x = c.x;
                root.y = c.y;
                if (root.selected) root.groupDragMoved(root.x - startX, root.y - startY);
            }
        }

        onReleased: (mouse) => {
            if (mouse.button !== Qt.LeftButton || toggledOnly) return;
            if (moved) {
                root.dragging = false;
                root.dragEnded();
                if (root.selected) {
                    root.groupDragEnded();
                } else {
                    let fx = root.x;
                    let fy = root.y;
                    if (typeof root.collisionCallback === "function") {
                        const resolved = root.collisionCallback(root, fx, fy, root.width, root.height);
                        if (resolved) {
                            fx = resolved.x;
                            fy = resolved.y;
                            root.x = fx;
                            root.y = fy;
                        }
                    }
                    root.geometryCommitted(fx, fy, root.width, root.height, false);
                }
            } else {
                root.openInFileManager();
            }
        }
        onCanceled: {
            const wasMoved = moved;
            moved = false;
            toggledOnly = false;
            if (root.dragging) {
                root.dragging = false;
                root.dragEnded();
                if (root.selected) {
                    root.groupDragEnded();
                } else if (wasMoved) {
                    let fx = root.x;
                    let fy = root.y;
                    if (typeof root.collisionCallback === "function") {
                        const resolved = root.collisionCallback(root, fx, fy, root.width, root.height);
                        if (resolved) {
                            fx = resolved.x;
                            fy = resolved.y;
                            root.x = fx;
                            root.y = fy;
                        }
                    }
                    root.geometryCommitted(fx, fy, root.width, root.height, false);
                }
            }
        }
    }

    // Inline right-click Folder Customizer popover (folders only — never loaded for files)
    Loader {
        id: customizerLoader
        active: root.entity.canEditFolderStyle
        sourceComponent: FolderEditDialog {
            folder: root
        }
    }

    // Dedicated right-click Native File Context Menu (files & .desktop apps only)
    Loader {
        id: fileMenuLoader
        active: root.entity.hasNativeFileMenu
        sourceComponent: FileContextMenu {
            folder: root
        }
    }

    // Inline Quick-Peek Popover (folders only)
    Loader {
        id: peekLoader
        active: root.entity.canPeekFolder
        sourceComponent: FolderPeekPopover {
            folder: root
        }
    }
}
