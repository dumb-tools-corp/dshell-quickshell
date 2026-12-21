import QtQuick
import QtQuick.Layouts
import Quickshell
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

    WidgetsPackageInstaller {
        id: packageInstaller
        onSchemaPathPicked: (skey, chosen) => view.updateSchemaField(skey, chosen, true)
        onWidgetInstalled: () => { view.activeCategory = "External"; }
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
        if (ev.key === Qt.Key_Escape || n === 0) return false;

        if (ev.key === Qt.Key_Down || (ctrl && ev.key === Qt.Key_N) || (ev.key === Qt.Key_Right && view.searchQuery.length === 0)) {
            view.selectedIndex = (view.selectedIndex + 1) % n;
            Qt.callLater(view.ensureSelectedVisible);
            return true;
        }
        if (ev.key === Qt.Key_Up || (ctrl && ev.key === Qt.Key_P) || (ev.key === Qt.Key_Left && view.searchQuery.length === 0)) {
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
        const meta = view.filteredWidgets[Math.max(0, Math.min(view.selectedIndex, n - 1))];
        if (!meta) return false;
        if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) {
            if (ctrl && meta.hasSettings) view.openWidgetSettings(meta.id);
            else Config.toggleWidget(meta.id, view.activeScreenName);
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
        const isOn = Config.desktopWidgetsEnabled && !!cfg.enabled;
        const isExp = !!cfg.expanded;
        const acts = [{
            label: isOn ? "Remove from Desktop" : "Add to Desktop",
            run: () => Config.toggleWidget(meta.id, view.activeScreenName)
        }];
        if (isOn) {
            acts.push({
                label: isExp ? "Switch to Compact Size" : "Switch to Expanded Size",
                run: () => view.setWidgetExpanded(meta.id, !isExp)
            });
            acts.push({
                label: "Move to Free Space",
                run: () => {
                    const spot = Config.findFreeDesktopSpot(cfg.width || cfg.compactWidth, cfg.height || cfg.compactHeight, meta.id, view.activeScreenName);
                    Config.updateWidgetForScreen(view.activeScreenName, meta.id, { x: spot.x, y: spot.y });
                    Notify.status("Moved " + meta.name + " to free space");
                }
            });
        }
        if (meta.hasSettings) {
            acts.push({ label: "Settings…", run: () => view.openWidgetSettings(meta.id, "settings") });
        }
        acts.push({ label: "Permissions & Info…", run: () => view.openWidgetSettings(meta.id, "permissions") });
        if (meta.source !== "builtin") {
            acts.push({ label: "Review Permissions Prompt", run: () => WidgetRegistry.requestReview(meta.id) });
            acts.push({ label: "Uninstall Widget", danger: true, run: () => view.uninstallExternalWidget(meta.id, true) });
        }
        view.ctxTitle = meta.name;
        view.ctxActions = acts;
        view.ctxActionIndex = 0;
        view.ctxOpen = true;
    }

    function setWidgetExpanded(widgetId, nextE) {
        const def = Config.defaultWidgetConfig(widgetId);
        Config.updateWidgetForScreen(view.activeScreenName, widgetId, {
            expanded: nextE,
            width: nextE ? def.expandedWidth : def.compactWidth,
            height: nextE ? def.expandedHeight : def.compactHeight
        });
    }

    function openNativeFolderPicker(target, title, acceptLabel, single, currentPath) {
        packageInstaller.openFolderPicker(target, title, acceptLabel, single, currentPath);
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

    readonly property string activeScreenName: ShellState.focusedScreen ? String(ShellState.focusedScreen.name || "") : ""

    readonly property int activeWidgetCount: {
        const _rev = Config.desktopLayoutRevision;
        const _wrev = WidgetRegistry.revision;
        if (!Config.desktopWidgetsEnabled) return 0;
        let c = 0;
        const list = WidgetRegistry.approvedWidgets;
        for (let i = 0; i < list.length; i++) {
            if (Config.getWidgetConfigForScreen(view.activeScreenName, list[i].id).enabled) c++;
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
        return Config.getWidgetConfigForScreen(view.activeScreenName, id);
    }

    function categoryLabel(cat) {
        return toolbar.categoryLabel(cat);
    }

    readonly property var filteredWidgets: {
        const _wrev = WidgetRegistry.revision;
        const q = searchQuery.trim().toLowerCase();
        const cat = activeCategory;
        if (cat === "Active") {
            const _rev = Config.desktopLayoutRevision;
            void _rev;
        }
        const out = [];
        const list = WidgetRegistry.approvedWidgets;
        for (let i = 0; i < list.length; i++) {
            const w = list[i];
            if (cat === "Active") {
                if (!Config.desktopWidgetsEnabled || !Config.getWidgetConfigForScreen(view.activeScreenName, w.id).enabled) continue;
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

        WidgetsViewToolbar {
            id: toolbar
            visible: !view.isEditing
            activeCategory: view.activeCategory
            activeWidgetCount: view.activeWidgetCount
            installing: packageInstaller.installing
            onCategorySelected: (cat) => view.activeCategory = cat
            onInstallRequested: view.openNativeFolderPicker(
                "installWidget",
                "Select Widget Package Folder (manifest.json)",
                "Install",
                true,
                Config.homeDir + "/.local/share/quickshell/widgets"
            )
            onScanRequested: {
                WidgetRegistry.scan();
                Notify.status("Scanning external widgets…");
            }
        }

        WidgetsPendingBanner {
            visible: !view.isEditing && WidgetRegistry.pendingWidgets.length > 0
        }

        Rectangle {
            visible: !view.isEditing
            Layout.fillWidth: true
            height: 1
            color: Theme.outline_variant
        }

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

                GridLayout {
                    visible: view.filteredWidgets.length > 0
                    Layout.fillWidth: true
                    columns: 2
                    columnSpacing: 10
                    rowSpacing: 10

                    Repeater {
                        id: widgetCardRep
                        model: view.filteredWidgets
                        delegate: WidgetsViewCard {
                            cfg: view.widgetState(modelData.id)
                            isSel: index === view.selectedIndex
                            confirmCardUninstallId: view.confirmCardUninstallId
                            onHovered: (rowIndex) => view.selectedIndex = rowIndex
                            onToggled: (rowIndex, wid) => {
                                view.selectedIndex = rowIndex;
                                Config.toggleWidget(wid, view.activeScreenName);
                            }
                            onContextRequested: (rowIndex, meta) => {
                                view.selectedIndex = rowIndex;
                                view.openWidgetContext(meta);
                            }
                            onUninstallClicked: (wid) => {
                                if (view.confirmCardUninstallId === wid) {
                                    cardUninstallResetTimer.stop();
                                    view.uninstallExternalWidget(wid, true);
                                } else {
                                    view.confirmCardUninstallId = wid;
                                    cardUninstallResetTimer.restart();
                                }
                            }
                            onConfigureClicked: (wid) => view.openWidgetSettings(wid)
                            onExpandToggled: (wid, nextE) => view.setWidgetExpanded(wid, nextE)
                        }
                    }
                }

                Item {
                    visible: view.filteredWidgets.length === 0
                    Layout.fillWidth: true
                    Layout.preferredHeight: 160

                    Column {
                        anchors.centerIn: parent
                        spacing: 6
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: Theme.icon("󰕮")
                            color: Theme.outline
                            font.family: Theme.iconFontFor("󰕮")
                            font.pixelSize: Theme.sf(28)
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: view.activeCategory === "Active" ? "No widgets enabled" : "No matching widgets"
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                        }
                    }
                }
            }
        }

        WidgetEditorView {
            hostView: view
        }
    }

    WidgetsContextMenu {
        open: view.ctxOpen
        title: view.ctxTitle
        actions: view.ctxActions
        actionIndex: view.ctxActionIndex
        onClosed: view.ctxOpen = false
        onIndexHovered: (idx) => view.ctxActionIndex = idx
        onActionTriggered: (act) => {
            const fn = act ? act.run : null;
            view.ctxOpen = false;
            if (typeof fn === "function") fn();
        }
    }
}
