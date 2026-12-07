import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../popups"
import "../widgets/WidgetCatalog.js" as Catalog
import ".."

// Clean, uncluttered Desktop Widgets manager inside Launcher's 760x520 frame.
Item {
    id: view

    property string searchQuery: ""
    property string activeCategory: "All"
    // Non-empty when editing settings / permissions for a widget id (e.g. "weather")
    property string editingTarget: ""
    property string editorTab: "settings" // "settings" | "permissions"
    property bool confirmUninstall: false
    property string confirmCardUninstallId: ""

    Component.onCompleted: WidgetRegistry.refresh()

    Timer {
        id: cardUninstallResetTimer
        interval: 3500
        repeat: false
        onTriggered: view.confirmCardUninstallId = ""
    }

    function uninstallExternalWidget(wid, purgeFiles) {
        const id = String(wid || "").trim();
        if (!id) return;
        const cur = Config.getWidgetConfig(id);
        if (cur && cur.enabled) {
            Config.updateWidget(id, { enabled: false });
        }
        view.confirmCardUninstallId = "";
        view.confirmUninstall = false;
        if (view.editingTarget === id) view.closeEditor();
        WidgetRegistry.removeWidget(id, !!purgeFiles);
    }

    readonly property bool isEditing: editingTarget.length > 0
    readonly property var editingMeta: {
        const _r = WidgetRegistry.revision;
        return editingTarget.length > 0 ? WidgetRegistry.byId(editingTarget) : null;
    }
    readonly property var editingSchema: (editingMeta && Array.isArray(editingMeta.settingsSchema)) ? editingMeta.settingsSchema : []
    readonly property string editingCustomSettingsUrl: (editingMeta && editingMeta.settingsUrl) ? String(editingMeta.settingsUrl) : ""
    readonly property bool editingIsPackage: !!(editingMeta && editingMeta.sourceUrl && String(editingMeta.sourceUrl).length > 0)
    readonly property bool editingHasSettingsForm: editingCustomSettingsUrl.length > 0 || editingSchema.length > 0
    property var schemaDraft: ({})
    property string _pickerTarget: "" // "schema:<key>"


    // Right-click options menu state (matches Launcher's options menu across all modes)
    property bool ctxOpen: false
    property string ctxTitle: ""
    property var ctxActions: []
    property int ctxActionIndex: 0
    property int selectedIndex: 0

    onSearchQueryChanged: selectedIndex = 0
    onActiveCategoryChanged: selectedIndex = 0
    onFilteredWidgetsChanged: {
        if (selectedIndex >= filteredWidgets.length) {
            selectedIndex = Math.max(0, filteredWidgets.length - 1);
        }
    }

    function ensureSelectedVisible() {
        if (selectedIndex < 0 || selectedIndex >= widgetCardRep.count) return;
        const item = widgetCardRep.itemAt(selectedIndex);
        if (!item) return;
        const topY = item.y;
        const botY = item.y + item.height;
        if (topY < widgetFlick.contentY) {
            widgetFlick.contentY = Math.max(0, topY - 6);
        } else if (botY > widgetFlick.contentY + widgetFlick.height) {
            widgetFlick.contentY = Math.max(0, botY - widgetFlick.height + 6);
        }
    }

    function handleKey(ev) {
        const ctrl = (ev.modifiers & Qt.ControlModifier) !== 0;
        if (view.ctxOpen) {
            const cn = view.ctxActions.length;
            if (ev.key === Qt.Key_Escape) { view.ctxOpen = false; return true; }
            if ((ev.key === Qt.Key_Down || (ctrl && ev.key === Qt.Key_N)) && cn > 0) {
                view.ctxActionIndex = (view.ctxActionIndex + 1) % cn;
                return true;
            }
            if ((ev.key === Qt.Key_Up || (ctrl && ev.key === Qt.Key_P)) && cn > 0) {
                view.ctxActionIndex = (view.ctxActionIndex - 1 + cn) % cn;
                return true;
            }
            if ((ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) && cn > 0) {
                const act = view.ctxActions[Math.max(0, Math.min(view.ctxActionIndex, cn - 1))];
                view.ctxOpen = false;
                if (act && typeof act.run === "function") act.run();
                return true;
            }
            return true;
        }
        if (view.isEditing) {
            if (ev.key === Qt.Key_Escape) { view.closeEditor(); return true; }
            return false;
        }
        const n = view.filteredWidgets.length;
        if (ev.key === Qt.Key_Escape) return false;
        if (n === 0) return false;

        if (ev.key === Qt.Key_Down || (ctrl && ev.key === Qt.Key_N)) {
            view.selectedIndex = (view.selectedIndex + 1) % n;
            Qt.callLater(view.ensureSelectedVisible);
            return true;
        }
        if (ev.key === Qt.Key_Up || (ctrl && ev.key === Qt.Key_P)) {
            view.selectedIndex = (view.selectedIndex - 1 + n) % n;
            Qt.callLater(view.ensureSelectedVisible);
            return true;
        }
        if (ev.key === Qt.Key_PageDown) {
            view.selectedIndex = Math.min(n - 1, view.selectedIndex + 4);
            Qt.callLater(view.ensureSelectedVisible);
            return true;
        }
        if (ev.key === Qt.Key_PageUp) {
            view.selectedIndex = Math.max(0, view.selectedIndex - 4);
            Qt.callLater(view.ensureSelectedVisible);
            return true;
        }
        if (ev.key === Qt.Key_Right && view.searchQuery.length === 0) {
            view.selectedIndex = (view.selectedIndex + 1) % n;
            Qt.callLater(view.ensureSelectedVisible);
            return true;
        }
        if (ev.key === Qt.Key_Left && view.searchQuery.length === 0) {
            view.selectedIndex = (view.selectedIndex - 1 + n) % n;
            Qt.callLater(view.ensureSelectedVisible);
            return true;
        }
        const meta = view.filteredWidgets[Math.max(0, Math.min(view.selectedIndex, n - 1))];
        if (!meta) return false;
        if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) {
            if (ctrl && meta.hasSettings) view.openWidgetSettings(meta.id);
            else Config.toggleWidget(meta.id);
            return true;
        }
        if (ctrl && (ev.key === Qt.Key_B || ev.key === Qt.Key_K)) {
            view.openWidgetContext(meta);
            return true;
        }
        return false;
    }

    function openWidgetContext(meta) {
        if (!meta) return;
        const cfg = view.widgetState(meta.id);
        const isOn = !!cfg.enabled;
        const isExp = !!cfg.expanded;
        const acts = [
            {
                label: isOn ? "Remove from Desktop" : "Add to Desktop",
                run: () => Config.toggleWidget(meta.id)
            }
        ];
        if (isOn) {
            acts.push({
                label: isExp ? "Switch to Compact Size" : "Switch to Expanded Size",
                run: () => {
                    const def = Config.defaultWidgetConfig(meta.id);
                    const nextE = !isExp;
                    Config.updateWidget(meta.id, {
                        expanded: nextE,
                        width: nextE ? def.expandedWidth : def.compactWidth,
                        height: nextE ? def.expandedHeight : def.compactHeight
                    });
                }
            });
            acts.push({
                label: "Move to Free Space",
                run: () => {
                    const spot = Config.findFreeDesktopSpot(cfg.width || cfg.compactWidth, cfg.height || cfg.compactHeight, meta.id, "");
                    Config.updateWidget(meta.id, { x: spot.x, y: spot.y });
                    Notify.status("Moved " + meta.name + " to free space");
                }
            });
        }
        if (meta.hasSettings) {
            acts.push({
                label: "Settings…",
                run: () => view.openWidgetSettings(meta.id, "settings")
            });
        }
        acts.push({
            label: "Permissions & Info…",
            run: () => view.openWidgetSettings(meta.id, "permissions")
        });
        if (meta.source !== "builtin") {
            acts.push({
                label: "Review Permissions Prompt",
                run: () => WidgetRegistry.requestReview(meta.id)
            });
            acts.push({
                label: "Uninstall Widget",
                danger: true,
                run: () => view.uninstallExternalWidget(meta.id, true)
            });
        }
        view.ctxTitle = meta.name;
        view.ctxActions = acts;
        view.ctxActionIndex = 0;
        view.ctxOpen = true;
    }

    function openNativeFolderPicker(target, title, acceptLabel, single, currentPath) {
        if (nativeFolderProc.running) return;
        view._pickerTarget = target;
        const cmd = [Config.helperBin, "pick-folder"];
        if (single) cmd.push("--single");
        if (title) { cmd.push("--title"); cmd.push(title); }
        if (acceptLabel) { cmd.push("--accept"); cmd.push(acceptLabel); }
        const cur = Config.expandHome(String(currentPath || "").trim());
        if (cur.length > 0) { cmd.push("--current"); cmd.push(cur); }
        ShellState.nativePickerActive = true;
        nativeFolderProc.command = cmd;
        nativeFolderProc.running = true;
    }

    Process {
        id: nativeFolderProc
        stdout: StdioCollector {
            onStreamFinished: {
                ShellState.nativePickerActive = false;
                try {
                    const obj = JSON.parse(String(text || "{}"));
                    const paths = Array.isArray(obj.paths) ? obj.paths : [];
                    if (paths.length === 0) return;
                    if (view._pickerTarget === "installWidget") {
                        const chosen = String(paths[0] || "").trim();
                        if (chosen.length > 0 && !installWidgetProc.running) {
                            installWidgetProc.command = [Config.helperBin, "widget", "register", chosen, "--no-notify"];
                            installWidgetProc.running = true;
                        }
                    } else if (view._pickerTarget.indexOf("schema:") === 0) {
                        const skey = view._pickerTarget.slice(7);
                        const chosen = Config.tildePath(String(paths[0]));
                        view.updateSchemaField(skey, chosen, true);
                    }
                } catch (e) {}
            }
        }
        onExited: ShellState.nativePickerActive = false
    }

    Process {
        id: installWidgetProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const obj = JSON.parse(String(text || "{}"));
                    if (obj && obj.ok && obj.widget) {
                        const wid = String(obj.widget.id || "");
                        const wname = String(obj.widget.name || wid || "Widget");
                        WidgetRegistry.refresh();
                        view.activeCategory = "External";
                        Notify.status("Installed widget: " + wname);
                        if (wid && (obj.widget.status === "pending" || obj.widget.status === "needs_review")) {
                            WidgetRegistry.requestReview(wid);
                        }
                    } else {
                        const err = (obj && obj.error) ? String(obj.error) : "Invalid widget package (missing manifest.json)";
                        Notify.status("Install failed: " + err);
                    }
                } catch (e) {
                    Notify.status("Install failed: invalid manifest or package directory");
                }
            }
        }
    }

    Component.onDestruction: {
        if (nativeFolderProc.running) ShellState.nativePickerActive = false;
    }

    function saveSchemaDraft(notifyUser) {
        if (!editingTarget || editingSchema.length === 0) return;
        const clean = {};
        for (let i = 0; i < editingSchema.length; i++) {
            const f = editingSchema[i];
            let v = schemaDraft.hasOwnProperty(f.key) ? schemaDraft[f.key] : f.fallback;
            if (f.type === "number") {
                let n = parseInt(v);
                if (isNaN(n)) n = Number(f.fallback) || 0;
                if (f.min !== undefined) n = Math.max(f.min, n);
                if (f.max !== undefined) n = Math.min(f.max, n);
                clean[f.key] = n;
            } else if (f.type === "toggle") {
                clean[f.key] = !!v;
            } else {
                clean[f.key] = String(v !== undefined && v !== null ? v : (f.fallback || ""));
            }
        }
        schemaDraft = clean;
        if (editingMeta && editingMeta.sourceUrl && String(editingMeta.sourceUrl).length > 0) {
            WidgetRegistry.saveExternalSettings(editingTarget, clean);
        } else {
            Config.setWidgetData(editingTarget + "_cfg", clean);
        }
        if (notifyUser) Notify.status((editingMeta ? editingMeta.name : "Widget") + " settings saved");
    }

    function updateSchemaField(key, val, autoSave) {
        const next = Object.assign({}, schemaDraft || {});
        next[key] = val;
        schemaDraft = next;
        if (autoSave) saveSchemaDraft(false);
    }

    readonly property int activeWidgetCount: {
        const _rev = Config.desktopLayoutRevision;
        const _wrev = WidgetRegistry.revision;
        let c = 0;
        const list = WidgetRegistry.approvedWidgets;
        for (let i = 0; i < list.length; i++) {
            if (Config.getWidgetConfig(list[i].id).enabled) c++;
        }
        return c;
    }

    function closeEditor() {
        editingTarget = "";
        confirmUninstall = false;
    }

    function openWidgetSettings(id, initialTab) {
        editingTarget = id;
        confirmUninstall = false;
        populateEditorFields(id);
        const meta = WidgetRegistry.byId(id);
        const hasSettingsForm = !!(meta && ((meta.settingsUrl && meta.settingsUrl.length > 0)
            || (Array.isArray(meta.settingsSchema) && meta.settingsSchema.length > 0)));
        if (initialTab === "permissions") editorTab = "permissions";
        else if (initialTab === "settings") editorTab = hasSettingsForm ? "settings" : "permissions";
        else editorTab = hasSettingsForm ? "settings" : "permissions";
    }

    function populateEditorFields(target) {
        const meta = WidgetRegistry.byId(target);
        if (meta && Array.isArray(meta.settingsSchema)) {
            const saved = (meta.sourceUrl && String(meta.sourceUrl).length > 0)
                ? WidgetRegistry.getExternalSettings(target)
                : Config.getWidgetData(target + "_cfg", {});
            const draft = {};
            for (let i = 0; i < meta.settingsSchema.length; i++) {
                const fld = meta.settingsSchema[i];
                draft[fld.key] = (saved && typeof saved === "object" && saved.hasOwnProperty(fld.key))
                                 ? saved[fld.key]
                                 : fld.fallback;
            }
            schemaDraft = draft;
        }
    }

    function widgetState(id) {
        const _rev = Config.desktopLayoutRevision;
        return Config.getWidgetConfig(id);
    }

    function categoryLabel(cat) {
        if (cat === "Active") {
            return view.activeWidgetCount > 0 ? ("Active (" + view.activeWidgetCount + ")") : "Active";
        }
        if (cat === "External") {
            const n = WidgetRegistry.approvedExternalWidgets.length;
            return n > 0 ? ("External (" + n + ")") : "External";
        }
        return cat;
    }

    readonly property var filteredWidgets: {
        const _rev = Config.desktopLayoutRevision;
        const _wrev = WidgetRegistry.revision;
        const q = searchQuery.trim().toLowerCase();
        const cat = activeCategory;
        const out = [];
        const list = WidgetRegistry.approvedWidgets;
        for (let i = 0; i < list.length; i++) {
            const w = list[i];
            if (cat === "Active") {
                if (!Config.getWidgetConfig(w.id).enabled) continue;
            } else if (cat === "External") {
                if (w.source === "builtin") continue;
            } else if (cat !== "All" && w.category !== cat) {
                continue;
            }
            if (q.length > 0) {
                const hay = (w.name + " " + w.category + " " + w.desc + " " + w.id + " " + w.source).toLowerCase();
                if (hay.indexOf(q) < 0) continue;
            }
            out.push(w);
        }
        return out;
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 10

        // ---- Single Clean Category Bar
        RowLayout {
            visible: !view.isEditing
            Layout.fillWidth: true
            spacing: 10

            Flickable {
                Layout.fillWidth: true
                Layout.preferredHeight: 28
                contentWidth: catStrip.implicitWidth
                contentHeight: height
                clip: true

                Row {
                    id: catStrip
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Repeater {
                        model: WidgetRegistry.categories
                        delegate: Rectangle {
                            id: cPill
                            required property string modelData
                            readonly property bool sel: view.activeCategory === modelData

                            width: cLbl.implicitWidth + 16
                            height: 26
                            radius: Config.cornerRadius
                            color: sel
                                   ? Theme.alpha(Theme.primary, 0.16)
                                   : (cMouse.containsMouse ? Theme.alpha(Theme.foreground, 0.06) : "transparent")

                            Behavior on color { ColorAnimation { duration: 100 } }

                            Accessible.role: Accessible.PageTab
                            Accessible.name: view.categoryLabel(cPill.modelData)

                            Text {
                                id: cLbl
                                anchors.centerIn: parent
                                text: view.categoryLabel(cPill.modelData)
                                color: cPill.sel ? Theme.primary : Theme.on_surface_variant
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.bold: cPill.sel
                            }

                            MouseArea {
                                id: cMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: view.activeCategory = cPill.modelData
                            }
                        }
                    }
                }
            }

            // One-click Install External Widget from any folder containing manifest.json
            Rectangle {
                implicitWidth: installRow.implicitWidth + 14
                implicitHeight: 26
                radius: Config.cornerRadius
                color: installM.containsMouse ? Theme.alpha(Theme.primary, 0.22) : Theme.alpha(Theme.primary, 0.12)
                border.width: 1
                border.color: installM.containsMouse ? Theme.primary : Theme.alpha(Theme.primary, 0.45)
                Accessible.role: Accessible.Button
                Accessible.name: "Install external widget from folder"

                Row {
                    id: installRow
                    anchors.centerIn: parent
                    spacing: 5
                    Text {
                        text: "󰐕"
                        color: Theme.primary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.bold: true
                    }
                    Text {
                        text: installWidgetProc.running ? "Installing…" : "Install"
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.bold: true
                    }
                }

                MouseArea {
                    id: installM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: view.openNativeFolderPicker(
                        "installWidget",
                        "Select Widget Package Folder (manifest.json)",
                        "Install",
                        true,
                        Config.homeDir + "/.local/share/quickshell/widgets"
                    )
                }
            }

            // Scan ~/.local/share/quickshell/widgets for newly dropped or updated packages
            Rectangle {
                implicitWidth: scanRow.implicitWidth + 14
                implicitHeight: 26
                radius: Config.cornerRadius
                color: scanM.containsMouse ? Theme.alpha(Theme.primary, 0.16) : Theme.surface
                border.width: 1
                border.color: scanM.containsMouse ? Theme.primary : Theme.outline_variant
                Accessible.role: Accessible.Button
                Accessible.name: "Scan external widget packages"

                Row {
                    id: scanRow
                    anchors.centerIn: parent
                    spacing: 5
                    Text {
                        text: "󰑐"
                        color: Theme.primary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                    }
                    Text {
                        text: WidgetRegistry.busy ? "Scanning…" : "Scan"
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                    }
                }

                MouseArea {
                    id: scanM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        WidgetRegistry.scan();
                        Notify.status("Scanning external widgets…");
                    }
                }
            }
        }

        // ---- Pending Review Banner for Newly Registered / Updated External Widgets
        Rectangle {
            visible: !view.isEditing && WidgetRegistry.pendingWidgets.length > 0
            Layout.fillWidth: true
            implicitHeight: pendCol.implicitHeight + 16
            radius: Config.cornerRadius
            color: Theme.alpha(Theme.warning, 0.12)
            border.width: 1
            border.color: Theme.alpha(Theme.warning, 0.55)

            ColumnLayout {
                id: pendCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 8
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Text {
                        text: "󰀪"
                        color: Theme.warning
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize
                    }
                    Text {
                        Layout.fillWidth: true
                        text: WidgetRegistry.pendingWidgets.length === 1
                            ? "1 widget waiting for permission approval"
                            : (WidgetRegistry.pendingWidgets.length + " widgets waiting for permission approval")
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.bold: true
                    }
                }

                Repeater {
                    model: WidgetRegistry.pendingWidgets
                    delegate: RowLayout {
                        id: pendItem
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            text: pendItem.modelData.icon || "󰕮"
                            color: Theme.warning
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                Layout.fillWidth: true
                                text: pendItem.modelData.name + (pendItem.modelData.status === "needs_review" ? " · Updated permissions" : " · New")
                                elide: Text.ElideRight
                                color: Theme.foreground
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.bold: true
                            }
                            Text {
                                Layout.fillWidth: true
                                text: pendItem.modelData.desc || Config.tildePath(pendItem.modelData.path)
                                elide: Text.ElideRight
                                color: Theme.on_surface_variant
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(10)
                            }
                        }

                        Rectangle {
                            implicitWidth: 68
                            implicitHeight: 24
                            radius: Config.cornerRadius
                            color: revM.containsMouse ? Qt.lighter(Theme.warning, 1.08) : Theme.warning
                            Accessible.role: Accessible.Button
                            Accessible.name: "Review permissions for " + pendItem.modelData.name

                            Text {
                                anchors.centerIn: parent
                                text: "Review"
                                color: Theme.on_warning
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(10)
                                font.bold: true
                            }
                            MouseArea {
                                id: revM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: WidgetRegistry.requestReview(pendItem.modelData.id)
                            }
                        }
                    }
                }
            }
        }

        Rectangle {
            visible: !view.isEditing
            Layout.fillWidth: true
            height: 1
            color: Theme.outline_variant
        }

        // ---- Main Scrollable Content
        Flickable {
            id: widgetFlick
            visible: !view.isEditing
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: width
            contentHeight: listCol.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            clip: true

            ColumnLayout {
                id: listCol
                width: parent.width
                spacing: 12

                // ---- Widgets 2-Column Grid (Primary Focus)
                GridLayout {
                    visible: view.filteredWidgets.length > 0
                    Layout.fillWidth: true
                    columns: 2
                    columnSpacing: 10
                    rowSpacing: 10

                    Repeater {
                        id: widgetCardRep
                        model: view.filteredWidgets
                        delegate: Rectangle {
                            id: wCard
                            required property var modelData
                            required property int index
                            readonly property var cfg: view.widgetState(modelData.id)
                            readonly property bool isOn: !!cfg.enabled
                            readonly property bool isExp: !!cfg.expanded
                            readonly property bool configurable: !!modelData.hasSettings
                            readonly property bool isSel: index === view.selectedIndex

                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            implicitHeight: wCol.implicitHeight + 20
                            radius: Config.cornerRadius
                            color: isSel
                                   ? Theme.alpha(Theme.primary, 0.14)
                                   : (isOn
                                      ? Theme.alpha(Theme.surface_variant, wCardMouse.containsMouse ? 0.85 : 0.68)
                                      : Theme.alpha(Theme.surface_variant, wCardMouse.containsMouse ? 0.50 : 0.28))
                            border.width: isSel ? 2 : 1
                            border.color: isSel ? Theme.primary : (isOn ? Theme.alpha(Theme.primary, 0.40) : Theme.outline_variant)
                            Accessible.role: Accessible.CheckBox
                            Accessible.name: wCard.modelData.name + (wCard.isOn ? " (Enabled)" : " (Disabled)")

                            Behavior on color { ColorAnimation { duration: 100 } }
                            Behavior on border.color { ColorAnimation { duration: 100 } }

                            // Clicking the card body toggles the widget; right-click opens options menu
                            MouseArea {
                                id: wCardMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onEntered: view.selectedIndex = wCard.index
                                onClicked: (ev) => {
                                    view.selectedIndex = wCard.index;
                                    if (ev.button === Qt.RightButton) view.openWidgetContext(wCard.modelData);
                                    else Config.toggleWidget(wCard.modelData.id);
                                }
                            }

                            ColumnLayout {
                                id: wCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 10
                                spacing: 7

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 10

                                    Rectangle {
                                        Layout.preferredWidth: 32
                                        Layout.preferredHeight: 32
                                        radius: Config.cornerRadius
                                        color: wCard.isOn
                                               ? Theme.alpha(Theme.primary, 0.16)
                                               : Theme.alpha(Theme.foreground, 0.05)

                                        Text {
                                            anchors.centerIn: parent
                                            text: wCard.modelData.icon
                                            color: wCard.isOn ? Theme.primary : Theme.on_surface_variant
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Math.max(13, Math.round(16 * Config.fontScale))
                                        }
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1

                                        Text {
                                            Layout.fillWidth: true
                                            text: wCard.modelData.name
                                            color: Theme.foreground
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fontSizeSmall
                                            font.bold: true
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: {
                                                const parts = [wCard.modelData.category];
                                                if (wCard.modelData.source !== "builtin") parts.push("External");
                                                if (wCard.isOn) parts.push(wCard.isExp ? "Expanded" : "Compact");
                                                return parts.join(" · ");
                                            }
                                            color: wCard.isOn ? Theme.primary : (wCard.modelData.source !== "builtin" ? Theme.warning : Theme.outline)
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Math.max(8, Math.round(9 * Config.fontScale))
                                            elide: Text.ElideRight
                                        }
                                    }

                                    // Direct 2-click Uninstall button for external widgets
                                    Rectangle {
                                        visible: wCard.modelData.source !== "builtin"
                                        readonly property bool armed: view.confirmCardUninstallId === wCard.modelData.id
                                        width: armed ? 60 : 24
                                        height: 24
                                        radius: Config.cornerRadius
                                        color: armed ? Theme.error
                                             : (uninstCardM.containsMouse ? Theme.alpha(Theme.error, 0.18) : "transparent")
                                        border.width: (armed || uninstCardM.containsMouse) ? 1 : 0
                                        border.color: Theme.error
                                        Accessible.role: Accessible.Button
                                        Accessible.name: armed ? ("Confirm uninstall " + wCard.modelData.name) : ("Uninstall " + wCard.modelData.name)

                                        Text {
                                            anchors.centerIn: parent
                                            text: parent.armed ? "Uninstall" : "󰆴"
                                            color: parent.armed ? Theme.on_error : (uninstCardM.containsMouse ? Theme.error : Theme.outline)
                                            font.family: Theme.fontFamily
                                            font.pixelSize: parent.armed ? 9 : Math.max(10, Math.round(12 * Config.fontScale))
                                            font.bold: parent.armed
                                        }

                                        MouseArea {
                                            id: uninstCardM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                const wid = String(wCard.modelData.id);
                                                if (view.confirmCardUninstallId === wid) {
                                                    cardUninstallResetTimer.stop();
                                                    view.uninstallExternalWidget(wid, true);
                                                } else {
                                                    view.confirmCardUninstallId = wid;
                                                    cardUninstallResetTimer.restart();
                                                }
                                            }
                                        }
                                    }

                                    // Ghost settings button (only for configurable widgets)
                                    Rectangle {
                                        visible: wCard.configurable
                                        width: 24
                                        height: 24
                                        radius: Config.cornerRadius
                                        color: penM.containsMouse ? Theme.alpha(Theme.primary, 0.20) : "transparent"
                                        Accessible.role: Accessible.Button
                                        Accessible.name: "Configure " + wCard.modelData.name

                                        Text {
                                            anchors.centerIn: parent
                                            text: "󰏫"
                                            color: penM.containsMouse ? Theme.primary : Theme.on_surface_variant
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Math.max(10, Math.round(12 * Config.fontScale))
                                        }

                                        MouseArea {
                                            id: penM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: view.openWidgetSettings(wCard.modelData.id)
                                        }
                                    }

                                    // Ghost compact/expand button (only when enabled)
                                    Rectangle {
                                        visible: wCard.isOn
                                        width: 24
                                        height: 24
                                        radius: Config.cornerRadius
                                        color: expM.containsMouse ? Theme.alpha(Theme.foreground, 0.10) : "transparent"

                                        Text {
                                            anchors.centerIn: parent
                                            text: wCard.isExp ? "󰊔" : "󰊓"
                                            color: expM.containsMouse ? Theme.foreground : Theme.on_surface_variant
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.sf(12)
                                        }

                                        MouseArea {
                                            id: expM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                const def = Config.defaultWidgetConfig(wCard.modelData.id);
                                                const nextE = !wCard.isExp;
                                                Config.updateWidget(wCard.modelData.id, {
                                                    expanded: nextE,
                                                    width: nextE ? def.expandedWidth : def.compactWidth,
                                                    height: nextE ? def.expandedHeight : def.compactHeight
                                                });
                                            }
                                        }
                                    }

                                    ToggleSwitch {
                                        checked: wCard.isOn
                                        onToggled: Config.toggleWidget(wCard.modelData.id)
                                    }
                                }

                                    Text {
                                        Layout.fillWidth: true
                                        text: wCard.modelData.desc
                                        wrapMode: Text.Wrap
                                        maximumLineCount: 2
                                        elide: Text.ElideRight
                                        color: Theme.alpha(Theme.on_surface_variant, 0.88)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                                    }
                            }
                        }
                    }
                }

                // Calm empty state
                Item {
                    visible: view.filteredWidgets.length === 0
                    Layout.fillWidth: true
                    Layout.preferredHeight: 160

                    Column {
                        anchors.centerIn: parent
                        spacing: 6
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "󰕮"
                            color: Theme.outline
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(28)
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: view.activeCategory === "Active"
                                  ? "No widgets enabled"
                                  : "No matching widgets"
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                        }
                    }
                }
            }
        }

        // ---- Inline Settings & Permissions Editor View (opened via pen icon 󰏫)
        WidgetEditorView {
            hostView: view
        }
    }

    // ---- Right-click Options Menu overlay (matches Launcher options menu across all modes)
    MouseArea {
        anchors.fill: parent
        visible: view.ctxOpen
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        z: 98
        onClicked: view.ctxOpen = false
    }

    Rectangle {
        visible: view.ctxOpen && view.ctxActions.length > 0
        z: 99
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: 14
        anchors.bottomMargin: 10
        width: 260
        height: ctxCol.implicitHeight + 12
        radius: 0
        color: Theme.surface_variant
        border.width: 1
        border.color: Theme.outline

        Column {
            id: ctxCol
            anchors.fill: parent
            anchors.margins: 6
            spacing: 2

            Text {
                visible: view.ctxTitle.length > 0
                leftPadding: 10
                topPadding: 3
                bottomPadding: 4
                text: view.ctxTitle.toUpperCase()
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(9)
                font.bold: true
            }

                Repeater {
                    model: view.ctxActions
                    delegate: Rectangle {
                        id: ctxAct
                        required property var modelData
                        required property int index
                        readonly property bool hi: index === view.ctxActionIndex || ctxActM.containsMouse
                        width: ctxCol.width
                        height: 30
                        radius: 0
                        color: hi ? Theme.alpha(Theme.primary, 0.22) : "transparent"
                        border.width: hi ? 1 : 0
                        border.color: Theme.alpha(Theme.primary, 0.5)
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.leftMargin: 10
                            text: ctxAct.modelData.label
                            color: ctxAct.modelData.danger ? Theme.error : Theme.on_surface
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize
                        }
                        MouseArea {
                            id: ctxActM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: view.ctxActionIndex = ctxAct.index
                            onClicked: {
                                const fn = ctxAct.modelData.run;
                                view.ctxOpen = false;
                                if (typeof fn === "function") fn();
                            }
                        }
                    }
                }
        }
    }
}
