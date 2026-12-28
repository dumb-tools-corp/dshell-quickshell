import QtQuick
import QtQuick.Layouts
import Quickshell
import "WidgetUtils.js" as WidgetUtils
import "DesktopEntityModel.js" as EntityModel
import ".."

// Dedicated right-click context menu for pinned desktop FILES (completely separate from
// FolderEditDialog). Presents actions native to the file's type (PDF, Image, Code/Text,
// Video, Audio, Archive, Document, Executable, or generic File) without folder icon/color tabs.
Rectangle {
    id: menu

    required property var folder

    property real animProgress: 0.0
    property var hoveredRow: null

    readonly property bool isOpen: !!(folder && folder.isFile && folder.fileMenuOpen)
    readonly property var _clampedPos: folder
        ? EntityModel.clampMenuRelativeToAnchor(
            folder.x, folder.y, folder.width, width, height,
            folder.boundsWidth, folder.boundsHeight,
            { top: ShellGeometry.desktopSafeTop, bottom: ShellGeometry.desktopSafeBottom, left: ShellGeometry.desktopSafeLeft, right: ShellGeometry.desktopSafeRight },
            10)
        : ({ opensLeft: false, x: 106, y: 0 })
    readonly property bool opensLeft: _clampedPos.opensLeft

    readonly property string absPath: folder ? Config.expandHome(String(folder.rootPath || "")) : ""
    readonly property string parentDir: {
        const idx = absPath.lastIndexOf("/");
        return idx > 0 ? absPath.slice(0, idx) : "/";
    }
    readonly property string fileName: {
        const idx = absPath.lastIndexOf("/");
        const base = idx >= 0 ? absPath.slice(idx + 1) : absPath;
        return base.length > 0 ? base : (folder ? String(folder.folderLabel || "File") : "File");
    }
    readonly property string ext: {
        const low = fileName.toLowerCase();
        const dot = low.lastIndexOf(".");
        return (dot > 0 && dot < low.length - 1) ? low.slice(dot + 1) : "";
    }
    readonly property string fileKind: {
        const e = ext;
        if (e === "pdf") return "pdf";
        if (["png", "jpg", "jpeg", "webp", "gif", "svg", "avif", "bmp", "ico", "tif", "tiff"].indexOf(e) >= 0) return "image";
        if (["mp4", "mkv", "webm", "mov", "avi", "m4v", "flv", "wmv"].indexOf(e) >= 0) return "video";
        if (["mp3", "flac", "wav", "ogg", "m4a", "opus", "aac", "wma"].indexOf(e) >= 0) return "audio";
        if (["zip", "tar", "gz", "tgz", "xz", "txz", "bz2", "tbz2", "7z", "rar", "zst"].indexOf(e) >= 0) return "archive";
        if (["doc", "docx", "odt", "rtf", "xls", "xlsx", "ods", "ppt", "pptx", "odp", "epub", "djvu", "xopp"].indexOf(e) >= 0) return "document";
        if (["appimage", "desktop"].indexOf(e) >= 0) return "app";
        if (["py", "js", "ts", "tsx", "jsx", "qml", "lua", "rs", "go", "c", "cpp", "cc", "h", "hpp", "sh", "bash", "zsh", "fish", "css", "html", "htm", "sql", "nix", "tex", "bib", "m", "r", "java", "kt", "swift", "rb", "php", "json", "toml", "yaml", "yml", "xml"].indexOf(e) >= 0) return "code";
        if (["txt", "md", "markdown", "csv", "tsv", "log", "ini", "conf", "cfg", "env"].indexOf(e) >= 0) return "text";
        return "file";
    }
    readonly property bool isDesktopFile: !!(folder && folder.isDesktopFile)
    readonly property var desktopEntry: (folder && folder.isDesktopFile) ? folder.desktopEntry : null
    readonly property var desktopActions: (desktopEntry && Array.isArray(desktopEntry.actions))
        ? desktopEntry.actions.slice(0, 6)
        : []
    readonly property string displayTitle: (desktopEntry && desktopEntry.name) ? String(desktopEntry.name) : fileName
    readonly property string displaySubtitle: (desktopEntry && desktopEntry.comment) ? String(desktopEntry.comment) : prettyDir
    readonly property string headerImageUrl: (folder && folder.desktopIconUrl && folder.desktopIconUrl.length > 0)
        ? String(folder.desktopIconUrl)
        : ((folder && folder.thumbnailUrl) ? String(folder.thumbnailUrl) : "")

    readonly property bool isRunnableScript: ["sh", "bash", "zsh", "fish", "py", "js", "rb", "pl"].indexOf(ext) >= 0
    readonly property string typeBadge: {
        if (isDesktopFile && desktopEntry && desktopEntry.valid) {
            return desktopEntry.type === "Link" ? "LINK" : "APP";
        }
        if (ext.length > 0 && ext.length <= 6) return ext.toUpperCase();
        if (fileKind === "file") return "FILE";
        return fileKind.toUpperCase();
    }
    readonly property string headerIcon: {
        switch (fileKind) {
            case "pdf": return "picture_as_pdf";
            case "image": return "image";
            case "video": return "movie";
            case "audio": return "music_note";
            case "archive": return "folder_zip";
            case "document": return "description";
            case "code": return "code";
            case "text": return "article";
            case "app": return "apps";
            default: return "description";
        }
    }
    readonly property string prettyDir: {
        const home = String(Config.homeDir || "");
        if (home.length > 0 && parentDir.indexOf(home) === 0) {
            return "~" + parentDir.slice(home.length);
        }
        return parentDir;
    }
    readonly property bool isPinnedToDock: {
        const list = Array.isArray(Config.dockPinnedFiles) ? Config.dockPinnedFiles : [];
        for (let i = 0; i < list.length; i++) {
            if (Config.expandHome(String(list[i] || "")) === absPath) return true;
        }
        return false;
    }

    readonly property var _scrubEnv: [
        "systemd-run", "--user", "--scope", "--slice=app.slice", "--collect", "--",
        "env",
        "-u", "QT_QUICK_BACKEND",
        "-u", "QSG_RENDER_LOOP",
        "-u", "QT_LOGGING_RULES",
        "-u", "MALLOC_CONF",
        "-u", "MALLOC_TRIM_THRESHOLD_",
        "-u", "MEMORY_PRESSURE_WATCH",
        "-u", "MEMORY_PRESSURE_WRITE",
        "--"
    ]

    function closeMenu() {
        if (folder) folder.fileMenuOpen = false;
    }

    function openDefault() {
        if (!absPath) return;
        closeMenu();
        if (fileKind === "app" && ext === "appimage") {
            Quickshell.execDetached([
                "env",
                "-u", "QT_QUICK_BACKEND",
                "-u", "QSG_RENDER_LOOP",
                "-u", "QT_LOGGING_RULES",
                "--",
                "sh", "-c",
                'if [ -x "$1" ]; then exec "$1"; elif command -v gio >/dev/null 2>&1; then exec gio open -- "$1"; else exec xdg-open "$1"; fi',
                "_", absPath
            ]);
            return;
        }
        if (fileKind === "app" && ext === "desktop") {
            if (folder && typeof folder.openInFileManager === "function") {
                folder.openInFileManager();
                return;
            }
            Quickshell.execDetached(_scrubEnv.concat([
                "sh", "-c",
                'if command -v gio >/dev/null 2>&1; then exec gio launch "$1"; else exec xdg-open "$1"; fi',
                "_", absPath
            ]));
            return;
        }
        Quickshell.execDetached(_scrubEnv.concat([
            "sh", "-c",
            'if command -v gio >/dev/null 2>&1; then exec gio open -- "$1"; else exec xdg-open "$1"; fi',
            "_", absPath
        ]));
    }

    function openPdf() {
        if (!absPath) return;
        closeMenu();
        const custom = String(Config.launcherPdfViewerCmd || "").trim();
        if (custom.length > 0) {
            const parts = custom.split(/\s+/).filter(s => s.length > 0);
            let replaced = false;
            const argv = [];
            for (let i = 0; i < parts.length; i++) {
                const tok = parts[i];
                if (tok.indexOf("{file}") >= 0) {
                    argv.push(tok.replace(/\{file\}/g, absPath));
                    replaced = true;
                } else if (tok.indexOf("{page}") >= 0) {
                    argv.push(tok.replace(/\{page\}/g, "1"));
                } else {
                    argv.push(tok);
                }
            }
            if (!replaced) argv.push(absPath);
            Quickshell.execDetached(_scrubEnv.concat(argv));
            return;
        }
        openDefault();
    }

    function openInBrowser() {
        if (!absPath) return;
        closeMenu();
        const fileUrl = "file://" + encodeURI(absPath);
        Quickshell.execDetached(_scrubEnv.concat([
            "sh", "-c",
            'if [ -n "$BROWSER" ]; then b="${BROWSER%%:*}"; if command -v "$b" >/dev/null 2>&1; then exec "$b" "$1"; fi; fi; ' +
            'for b in helium-browser zen-browser firefox chromium google-chrome brave; do ' +
            '  if command -v "$b" >/dev/null 2>&1; then exec "$b" "$1"; fi; ' +
            'done; exec xdg-open "$1"',
            "_", fileUrl
        ]));
    }

    function copyPdfText() {
        if (!absPath) return;
        closeMenu();
        Quickshell.execDetached([
            "sh", "-c",
            'if command -v pdftotext >/dev/null 2>&1; then pdftotext -- "$1" - | wl-copy; fi',
            "_", absPath
        ]);
        Notify.status("Copied PDF text to clipboard");
    }

    function openInEditor() {
        if (!absPath) return;
        closeMenu();
        const raw = String(Config.launcherEditorCmd || "nvim {file}").trim();
        const parts = raw.split(/\s+/).filter(s => s.length > 0);
        const argv = [];
        let replaced = false;
        for (let i = 0; i < parts.length; i++) {
            const tok = parts[i];
            if (tok.indexOf("{line}") >= 0) continue;
            if (tok.indexOf("{file}") >= 0) {
                argv.push(tok.replace(/\{file\}/g, absPath));
                replaced = true;
            } else {
                argv.push(tok);
            }
        }
        if (argv.length === 0) argv.push("nvim");
        if (!replaced) argv.push(absPath);
        const finalCmd = Config.launcherEditorInTerminal
            ? WidgetUtils.terminalExecArgs(Config.terminalCmd, argv)
            : argv;
        Quickshell.execDetached(_scrubEnv.concat(finalCmd));
    }

    function runScriptInTerminal() {
        if (!absPath) return;
        closeMenu();
        const shellCmd = 'cd "$1" && if [ -x "$2" ]; then "$2"; else ' +
            'case "$3" in py) python3 "$2";; js) node "$2";; rb) ruby "$2";; pl) perl "$2";; fish) fish "$2";; zsh) zsh "$2";; *) sh "$2";; esac; fi; ' +
            'echo ""; read -rp "Press Enter to close..." _';
        const execArgv = ["sh", "-c", shellCmd, "_", parentDir, absPath, ext];
        Quickshell.execDetached(_scrubEnv.concat(WidgetUtils.terminalExecArgs(Config.terminalCmd, execArgv)));
    }

    function copyFileContents() {
        if (!absPath) return;
        closeMenu();
        Quickshell.execDetached(["sh", "-c", 'wl-copy < "$1"', "_", absPath]);
        Notify.status("Copied file contents");
    }

    function copyImage() {
        if (!absPath) return;
        closeMenu();
        const mimeMap = {
            png: "image/png",
            jpg: "image/jpeg",
            jpeg: "image/jpeg",
            webp: "image/webp",
            gif: "image/gif",
            svg: "image/svg+xml",
            bmp: "image/bmp"
        };
        const mime = mimeMap[ext] || "image/png";
        Quickshell.execDetached(["sh", "-c", 'wl-copy --type "$1" < "$2"', "_", mime, absPath]);
        Notify.status("Copied image to clipboard");
    }

    function setAsWallpaper() {
        if (!absPath) return;
        closeMenu();
        Theme.applyWallpaper(absPath, "");
    }

    function ocrImage(math) {
        if (!absPath) return;
        closeMenu();
        const args = ["dsearch", "ocr", "file", absPath];
        if (math) args.push("--math");
        Quickshell.execDetached(args);
    }

    function extractArchiveHere() {
        if (!absPath) return;
        closeMenu();
        const script =
            'file="$1"; dir=$(dirname "$file"); base=$(basename "$file"); ' +
            'stem="${base%.*}"; case "$stem" in *.tar) stem="${stem%.tar}";; esac; ' +
            'out="$dir/$stem"; n=2; while [ -e "$out" ]; do out="$dir/${stem}_${n}"; n=$((n+1)); done; ' +
            'mkdir -p "$out" || exit 1; ' +
            'if command -v bsdtar >/dev/null 2>&1; then bsdtar -xf "$file" -C "$out"; ' +
            'elif command -v 7z >/dev/null 2>&1; then 7z x -o"$out" -- "$file" >/dev/null; ' +
            'elif command -v unzip >/dev/null 2>&1; then unzip -q "$file" -d "$out"; fi';
        Quickshell.execDetached(["sh", "-c", script, "_", absPath]);
        Notify.status("Extracting " + fileName + "…");
    }

    function showInFolder() {
        if (!absPath) return;
        closeMenu();
        Quickshell.execDetached([Config.helperBin, "show-in-folder", absPath]);
    }

    function openTerminalHere() {
        if (!parentDir) return;
        closeMenu();
        const t = String(Config.terminalCmd || "ghostty").trim() || "ghostty";
        const base = t.slice(t.lastIndexOf("/") + 1).toLowerCase();
        let cmd;
        if (base === "ghostty") cmd = [t, "--working-directory=" + parentDir];
        else if (base === "kitty") cmd = [t, "--directory", parentDir];
        else if (base === "foot" || base === "alacritty") cmd = [t, "--working-directory", parentDir];
        else if (base === "wezterm") cmd = [t, "start", "--cwd", parentDir];
        else cmd = ["sh", "-c", 'cd "$1" && exec "$2"', "_", parentDir, t];
        Quickshell.execDetached(_scrubEnv.concat(cmd));
    }

    function copyPath() {
        if (!absPath) return;
        closeMenu();
        Quickshell.execDetached(["wl-copy", "--", absPath]);
        Notify.status("Copied path");
    }

    function toggleDockPin() {
        if (!absPath) return;
        closeMenu();
        const cur = Array.isArray(Config.dockPinnedFiles) ? Config.dockPinnedFiles.slice() : [];
        let foundIdx = -1;
        for (let i = 0; i < cur.length; i++) {
            if (Config.expandHome(String(cur[i] || "")) === absPath) {
                foundIdx = i;
                break;
            }
        }
        if (foundIdx >= 0) cur.splice(foundIdx, 1);
        else cur.push(absPath);
        Config.set("dockPinnedFiles", cur);
    }

    onIsOpenChanged: {
        if (isOpen) {
            closeAnim.stop();
            animProgress = 0.0;
            openAnim.restart();
        } else {
            hoveredRow = null;
            openAnim.stop();
            closeAnim.restart();
        }
    }

    NumberAnimation {
        id: openAnim
        target: menu
        property: "animProgress"
        from: 0.0
        to: 1.0
        duration: 140
        easing.type: Easing.OutCubic
    }

    NumberAnimation {
        id: closeAnim
        target: menu
        property: "animProgress"
        to: 0.0
        duration: 90
        easing.type: Easing.OutCubic
    }

    onVisibleChanged: if (!visible) hoveredRow = null

    visible: menu.isOpen || menu.animProgress > 0.001
    enabled: menu.isOpen
    z: 60
    width: 248
    height: menuCol.implicitHeight + 16
    x: menu._clampedPos.x
    y: menu._clampedPos.y
    opacity: menu.animProgress
    transform: [
        Scale {
            origin.x: menu.opensLeft ? menu.width : 0
            origin.y: 16
            xScale: 0.96 + 0.04 * menu.animProgress
            yScale: 0.94 + 0.06 * menu.animProgress
        },
        Translate {
            x: (1.0 - menu.animProgress) * (menu.opensLeft ? 6 : -6)
        }
    ]

    radius: Theme.popupRadius
    color: Theme.surface
    border.width: Theme.popupBorderWidth
    border.color: Theme.popupBorderColor
    Accessible.role: Accessible.PopupMenu
    Accessible.name: menu.fileName + " file menu"

    // Absorb stray clicks inside the menu
    MouseArea { anchors.fill: parent }

    Column {
        id: menuCol
        anchors.fill: parent
        anchors.margins: 8
        spacing: 2

        // Native file header: thumbnail/type icon + filename + type badge + directory
        Item {
            width: menuCol.width
            height: 44

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 6
                anchors.rightMargin: 6
                spacing: 9

                // Small file thumbnail or native type icon
                Rectangle {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    radius: Theme.iconMicroRadius
                    color: Theme.surfaceContainerHigh
                    border.width: 1
                    border.color: Theme.alpha(Theme.outline_variant, 0.8)
                    clip: true

                    Image {
                        id: hdrThumb
                        anchors.fill: parent
                        anchors.margins: 1
                        source: menu.headerImageUrl
                        visible: status === Image.Ready && source.toString().length > 0
                        fillMode: menu.isDesktopFile ? Image.PreserveAspectFit : Image.PreserveAspectCrop
                        asynchronous: true
                        smooth: true
                        sourceSize: Qt.size(64, 64)
                    }

                    M3Icon {
                        anchors.centerIn: parent
                        visible: !hdrThumb.visible
                        icon: menu.headerIcon
                        size: Theme.sf(16)
                        color: Theme.primary
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            Layout.fillWidth: true
                            text: menu.displayTitle
                            elide: Text.ElideMiddle
                            color: Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.bold: true
                        }

                        Rectangle {
                            Layout.preferredWidth: badgeLbl.implicitWidth + 8
                            Layout.preferredHeight: 16
                            radius: Theme.iconMicroRadius
                            color: Theme.alpha(Theme.primary, 0.16)
                            border.width: 1
                            border.color: Theme.alpha(Theme.primary, 0.4)

                            Text {
                                id: badgeLbl
                                anchors.centerIn: parent
                                text: menu.typeBadge
                                color: Theme.primary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(8)
                                font.bold: true
                            }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: menu.displaySubtitle
                        elide: menu.desktopEntry && menu.desktopEntry.comment ? Text.ElideRight : Text.ElideLeft
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(9)
                    }
                }
            }
        }

        Rectangle {
            width: parent.width
            height: 1
            color: Theme.alpha(Theme.outline_variant, 0.7)
        }

        // ---- PDF-native actions ----
        FMenuRow {
            visible: menu.fileKind === "pdf"
            icon: "picture_as_pdf"
            label: "Open PDF"
            accent: true
            onClicked: menu.openPdf()
        }
        FMenuRow {
            visible: menu.fileKind === "pdf"
            icon: "open_in_new"
            label: "Open in Browser"
            onClicked: menu.openInBrowser()
        }
        FMenuRow {
            visible: menu.fileKind === "pdf"
            icon: "content_copy"
            label: "Copy PDF Text"
            onClicked: menu.copyPdfText()
        }

        // ---- Image-native actions ----
        FMenuRow {
            visible: menu.fileKind === "image"
            icon: "image"
            label: "Open Image"
            accent: true
            onClicked: menu.openDefault()
        }
        FMenuRow {
            visible: menu.fileKind === "image"
            icon: "content_copy"
            label: "Copy Image"
            onClicked: menu.copyImage()
        }
        FMenuRow {
            visible: menu.fileKind === "image"
            icon: "wallpaper"
            label: "Set as Wallpaper"
            onClicked: menu.setAsWallpaper()
        }
        FMenuRow {
            visible: menu.fileKind === "image"
            icon: "document_scanner"
            label: "Extract Text (OCR)"
            onClicked: menu.ocrImage(false)
        }
        FMenuRow {
            visible: menu.fileKind === "image"
            icon: "auto_awesome"
            label: "Recognise Formula (LaTeX)"
            onClicked: menu.ocrImage(true)
        }

        // ---- Code / Text-native actions ----
        FMenuRow {
            visible: menu.fileKind === "code" || menu.fileKind === "text"
            icon: "code"
            label: "Open in Editor"
            accent: true
            onClicked: menu.openInEditor()
        }
        FMenuRow {
            visible: menu.fileKind === "code" || menu.fileKind === "text"
            icon: "open_in_new"
            label: "Open Default"
            onClicked: menu.openDefault()
        }
        FMenuRow {
            visible: (menu.fileKind === "code" || menu.fileKind === "text") && menu.isRunnableScript
            icon: "play_arrow"
            label: "Run in Terminal"
            onClicked: menu.runScriptInTerminal()
        }
        FMenuRow {
            visible: menu.fileKind === "code" || menu.fileKind === "text"
            icon: "content_copy"
            label: "Copy File Contents"
            onClicked: menu.copyFileContents()
        }

        // ---- Video-native actions ----
        FMenuRow {
            visible: menu.fileKind === "video"
            icon: "play_arrow"
            label: "Play Video"
            accent: true
            onClicked: menu.openDefault()
        }

        // ---- Audio-native actions ----
        FMenuRow {
            visible: menu.fileKind === "audio"
            icon: "music_note"
            label: "Play Audio"
            accent: true
            onClicked: menu.openDefault()
        }

        // ---- Archive-native actions ----
        FMenuRow {
            visible: menu.fileKind === "archive"
            icon: "folder_zip"
            label: "Open Archive"
            accent: true
            onClicked: menu.openDefault()
        }
        FMenuRow {
            visible: menu.fileKind === "archive"
            icon: "archive"
            label: "Extract Here"
            onClicked: menu.extractArchiveHere()
        }

        // ---- Document-native actions ----
        FMenuRow {
            visible: menu.fileKind === "document"
            icon: "description"
            label: "Open Document"
            accent: true
            onClicked: menu.openDefault()
        }

        // ---- AppImage / .desktop Entry actions ----
        FMenuRow {
            visible: menu.fileKind === "app"
            icon: (menu.desktopEntry && menu.desktopEntry.type === "Link") ? "open_in_new" : "play_arrow"
            label: (menu.desktopEntry && menu.desktopEntry.type === "Link")
                ? "Open Link"
                : (menu.desktopEntry && menu.desktopEntry.name ? ("Launch " + menu.desktopEntry.name) : "Launch")
            accent: true
            onClicked: menu.openDefault()
        }
        Repeater {
            model: menu.desktopActions
            delegate: FMenuRow {
                required property var modelData
                icon: "chevron_right"
                label: String(modelData.name || modelData.id || "Action")
                onClicked: {
                    menu.closeMenu();
                    if (menu.folder && typeof menu.folder.launchDesktopExec === "function") {
                        menu.folder.launchDesktopExec(modelData.exec);
                    }
                }
            }
        }
        FMenuRow {
            visible: menu.isDesktopFile
            icon: "code"
            label: "Edit .desktop File"
            onClicked: menu.openInEditor()
        }

        // ---- Generic file action ----
        FMenuRow {
            visible: menu.fileKind === "file"
            icon: "open_in_new"
            label: "Open"
            accent: true
            onClicked: menu.openDefault()
        }

        Rectangle {
            width: parent.width
            height: 1
            color: Theme.alpha(Theme.outline_variant, 0.7)
        }

        // ---- Common file actions ----
        FMenuRow {
            icon: "folder_open"
            label: "Show in Folder"
            onClicked: menu.showInFolder()
        }
        FMenuRow {
            icon: "terminal"
            label: "Open Terminal Here"
            onClicked: menu.openTerminalHere()
        }
        FMenuRow {
            icon: "link"
            label: "Copy Path"
            onClicked: menu.copyPath()
        }
        FMenuRow {
            icon: "push_pin"
            label: menu.isPinnedToDock ? "Unpin from Dock" : "Pin to Dock"
            onClicked: menu.toggleDockPin()
        }

        Rectangle {
            width: parent.width
            height: 1
            color: Theme.alpha(Theme.outline_variant, 0.7)
        }

        FMenuRow {
            icon: "delete"
            label: "Remove from Desktop"
            toneColor: Theme.error
            onClicked: {
                menu.closeMenu();
                if (menu.folder) menu.folder.removeRequested();
            }
        }
    }

    component FMenuRow: Rectangle {
        id: fRow
        property string icon: ""
        property string label: ""
        property bool accent: false
        property color toneColor: "transparent"
        signal clicked()

        readonly property bool isHovered: menu.hoveredRow === fRow

        width: menuCol.width
        height: 32
        radius: Theme.controlRadius
        color: fRow.isHovered
            ? (fRow.accent ? Theme.primaryContainer : Theme.surfaceContainerHigh)
            : "transparent"
        Behavior on color { ColorAnimation { duration: 75; easing.type: Easing.OutCubic } }
        Accessible.role: Accessible.MenuItem
        Accessible.name: fRow.label

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            spacing: 10

            M3Icon {
                Layout.preferredWidth: 18
                icon: fRow.icon
                size: Theme.sf(15)
                color: fRow.toneColor.a > 0 ? fRow.toneColor
                     : (fRow.accent ? Theme.primary : Theme.foreground)
            }

            Text {
                Layout.fillWidth: true
                text: fRow.label
                elide: Text.ElideRight
                color: fRow.toneColor.a > 0 ? fRow.toneColor
                     : (fRow.accent ? Theme.primary : Theme.foreground)
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: fRow.accent || fRow.toneColor.a > 0
            }
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: menu.hoveredRow = fRow
            onExited: if (menu.hoveredRow === fRow) menu.hoveredRow = null
            onClicked: fRow.clicked()
        }
    }
}
