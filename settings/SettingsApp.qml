import QtQuick
import QtQuick.Layouts
import Quickshell
import "SettingsCatalog.js" as Cat
import ".."

// Standalone, tilable, closable Settings application window (xdg-toplevel via FloatingWindow).
// Styled after GNOME Settings (AdwNavigationSplitView + AdwPreferencesPage + AdwPreferencesGroup),
// themed with Quickshell's brutalist/M3 tokens, backed live by HyprSettings, Config, Theme & NightLight.
FloatingWindow {
    id: win

    property bool open: false
    property string activeCat: "appearance"
    property string searchQuery: ""
    property bool searchOpen: false
    property bool showAdvanced: false
    property bool menuOpen: false
    property bool confirmReset: false
    property bool narrowSidebarOpen: false
    property var navHistory: []
    property var navForwardHistory: []
    property int navDirection: 1
    property bool navSlideActive: false

    readonly property bool canGoBackHistory: !!(navHistory && navHistory.length > 0)
    readonly property bool canGoForwardHistory: !!(navForwardHistory && navForwardHistory.length > 0)

    readonly property bool narrowMode: width < 640
    readonly property bool railMode: width >= 640 && width < 860 && !searchOpen
    readonly property int overrideCount: Object.keys(HyprSettings.overrides || ({})).length
    readonly property int historyCount: Array.isArray(HyprSettings.history) ? HyprSettings.history.length : 0
    readonly property var groupedSections: Cat.groupItems(activeCat, searchQuery, showAdvanced)

    title: "Settings"
    color: Theme.background
    implicitWidth: 960
    implicitHeight: 680
    minimumSize: Qt.size(560, 420)
    visible: open

    onClosed: {
        win.open = false;
        win.menuOpen = false;
        win.confirmReset = false;
    }

    onVisibleChanged: {
        HyprSettings.markActive(visible);
        if (!visible) {
            win.menuOpen = false;
            win.confirmReset = false;
        }
    }

    function _currentNavEntry() {
        return {
            cat: String(win.activeCat || "appearance"),
            subTab: String(contentPane.pointerSubTab || "mouse"),
            layoutTab: String(contentPane.layoutSubTab || "layout")
        };
    }

    function selectCategory(catId, pushHistory) {
        const legacySub = Cat.subTabForLegacyCat(catId);
        const target = Cat.validCategoryId(catId);
        contentPane.clearItemTarget();
        if (pushHistory && (target !== win.activeCat || legacySub.length > 0)) {
            const hist = (win.navHistory || []).slice(-23);
            hist.push(win._currentNavEntry());
            win.navHistory = hist;
            win.navForwardHistory = [];
            win.navDirection = 1;
            win.navSlideActive = false;
        }
        win.activeCat = target;
        if (legacySub.length > 0) win._applySubTab(target, legacySub);
        win.searchQuery = "";
        sidebar.clearSearchInput();
        win.confirmReset = false;
        if (win.narrowMode) win.narrowSidebarOpen = false;
        contentPane.scrollToTop();
        keyScope.forceActiveFocus();
    }

    function _applySubTab(cat, tab) {
        const t = String(tab || "").trim().toLowerCase();
        if (!t) return;
        if (cat === "layout" && (t === "layout" || t === "rules")) contentPane.layoutSubTab = t;
        else if (cat === "mouse" && (t === "mouse" || t === "touchpad" || t === "gestures")) contentPane.pointerSubTab = t;
        else if (cat === "privacy" && (t === "privacy" || t === "security" || t === "users")) contentPane.privacySubTab = t;
        else if (cat === "apps" && (t === "installed" || t === "startup" || t === "services")) contentPane.appsSubTab = t;
    }

    function selectPrivacySubTab(tab) {
        const order = ["privacy", "security", "users"];
        const nextTab = order.indexOf(String(tab || "")) >= 0 ? String(tab) : "privacy";
        if (nextTab === contentPane.privacySubTab) return;
        const hist = (win.navHistory || []).slice(-23);
        hist.push(win._currentNavEntry());
        win.navHistory = hist;
        win.navForwardHistory = [];
        win.navDirection = order.indexOf(nextTab) > order.indexOf(contentPane.privacySubTab) ? 1 : -1;
        win.navSlideActive = true;
        contentPane.privacySubTab = nextTab;
        contentPane.scrollToTop();
    }

    function selectAppsSubTab(tab) {
        const order = ["installed", "startup", "services"];
        const nextTab = order.indexOf(String(tab || "")) >= 0 ? String(tab) : "installed";
        if (nextTab === contentPane.appsSubTab) return;
        const hist = (win.navHistory || []).slice(-23);
        hist.push(win._currentNavEntry());
        win.navHistory = hist;
        win.navForwardHistory = [];
        win.navDirection = order.indexOf(nextTab) > order.indexOf(contentPane.appsSubTab) ? 1 : -1;
        win.navSlideActive = true;
        contentPane.appsSubTab = nextTab;
        contentPane.scrollToTop();
    }

    function selectPointerSubTab(tab) {
        const order = ["mouse", "touchpad", "gestures"];
        const nextTab = order.indexOf(String(tab || "")) >= 0 ? String(tab) : "mouse";
        if (nextTab === contentPane.pointerSubTab) return;
        const hist = (win.navHistory || []).slice(-23);
        hist.push(win._currentNavEntry());
        win.navHistory = hist;
        win.navForwardHistory = [];
        win.navDirection = order.indexOf(nextTab) > order.indexOf(contentPane.pointerSubTab) ? 1 : -1;
        win.navSlideActive = true;
        contentPane.pointerSubTab = nextTab;
        contentPane.scrollToTop();
    }

    function selectLayoutSubTab(tab) {
        const nextTab = String(tab || "") === "rules" ? "rules" : "layout";
        if (nextTab === contentPane.layoutSubTab) return;
        const hist = (win.navHistory || []).slice(-23);
        hist.push(win._currentNavEntry());
        win.navHistory = hist;
        win.navForwardHistory = [];
        win.navDirection = nextTab === "rules" ? 1 : -1;
        win.navSlideActive = true;
        contentPane.layoutSubTab = nextTab;
        contentPane.scrollToTop();
    }

    function goBack() {
        if (win.menuOpen) {
            win.menuOpen = false;
            win.confirmReset = false;
            return true;
        }
        if (contentPane.canGoBackSubPage) {
            contentPane.goBackSubPage();
            return true;
        }
        if (!win.navHistory || win.navHistory.length === 0) return false;
        const back = win.navHistory.slice();
        const prev = back.pop();
        const fwd = (win.navForwardHistory || []).slice(-23);
        fwd.push(win._currentNavEntry());
        win.navHistory = back;
        win.navForwardHistory = fwd;
        win.navDirection = -1;
        win.navSlideActive = true;
        const targetCat = Cat.validCategoryId(typeof prev === "string" ? prev : prev.cat);
        const targetSubTab = (prev && typeof prev === "object" && prev.subTab) ? String(prev.subTab) : "mouse";
        const targetLayoutTab = (prev && typeof prev === "object" && prev.layoutTab) ? String(prev.layoutTab) : "layout";
        contentPane.clearItemTarget();
        win.activeCat = targetCat;
        if (targetCat === "mouse") contentPane.pointerSubTab = targetSubTab;
        if (targetCat === "layout") contentPane.layoutSubTab = targetLayoutTab;
        win.searchQuery = "";
        sidebar.clearSearchInput();
        win.confirmReset = false;
        if (win.narrowMode) win.narrowSidebarOpen = false;
        contentPane.scrollToTop();
        keyScope.forceActiveFocus();
        return true;
    }

    function goForward() {
        if (win.menuOpen) {
            win.menuOpen = false;
            win.confirmReset = false;
            return true;
        }
        if (!win.navForwardHistory || win.navForwardHistory.length === 0) return false;
        const fwd = win.navForwardHistory.slice();
        const next = fwd.pop();
        const back = (win.navHistory || []).slice(-23);
        back.push(win._currentNavEntry());
        win.navForwardHistory = fwd;
        win.navHistory = back;
        win.navDirection = 1;
        win.navSlideActive = true;
        const targetCat = Cat.validCategoryId(typeof next === "string" ? next : next.cat);
        const targetSubTab = (next && typeof next === "object" && next.subTab) ? String(next.subTab) : "mouse";
        const targetLayoutTab = (next && typeof next === "object" && next.layoutTab) ? String(next.layoutTab) : "layout";
        contentPane.clearItemTarget();
        win.activeCat = targetCat;
        if (targetCat === "mouse") contentPane.pointerSubTab = targetSubTab;
        if (targetCat === "layout") contentPane.layoutSubTab = targetLayoutTab;
        win.searchQuery = "";
        sidebar.clearSearchInput();
        win.confirmReset = false;
        if (win.narrowMode) win.narrowSidebarOpen = false;
        contentPane.scrollToTop();
        keyScope.forceActiveFocus();
        return true;
    }

    function _findCatalogItem(itemId) {
        const id = String(itemId || "").trim();
        if (id.length === 0) return null;
        for (let i = 0; i < Cat.ITEMS.length; i++) {
            if (String(Cat.ITEMS[i].id) === id) return Cat.ITEMS[i];
        }
        return null;
    }

    function _focusCatalogItem(rawItemId) {
        let raw = String(rawItemId || "").trim();
        if (raw.length === 0) return;
        let subTab = "";
        let id = raw;
        const colon = raw.indexOf(":");
        if (colon >= 0) {
            subTab = raw.slice(0, colon).trim().toLowerCase();
            id = raw.slice(colon + 1).trim();
        }
        if (subTab.length > 0) win._applySubTab(win.activeCat, subTab);
        const item = win._findCatalogItem(id);
        if (item) {
            if (item.advanced && !win.showAdvanced) win.showAdvanced = true;
            if (item.subTab) win._applySubTab(item.cat, item.subTab);
            if (item.cat === "mouse") {
                const touchpadIds = ["natural_scroll", "tap_to_click", "dwt", "drag_lock", "tp_scroll"];
                contentPane.pointerSubTab = touchpadIds.indexOf(id) >= 0 ? "touchpad" : "mouse";
            }
        }
        if (id.length > 0) contentPane.focusItem(id);
    }

    function isTextInputFocused() {
        const item = win.activeFocusItem;
        if (!item) return false;
        const s = String(item);
        return s.indexOf("QQuickTextInput") === 0 || s.indexOf("QQuickTextEdit") === 0
            || item.cursorPosition !== undefined;
    }

    function openApp(catId, itemId) {
        const item = String(itemId || "").trim();
        if (catId && String(catId).trim().length > 0) {
            win.selectCategory(catId, false);
            win.searchOpen = false;
        }
        win.menuOpen = false;
        win.confirmReset = false;
        win.open = true;
        HyprSettings.markActive(true);
        if (item.length > 0) Qt.callLater(() => win._focusCatalogItem(item));
        Qt.callLater(() => keyScope.forceActiveFocus());
    }

    function toggleApp(catId) {
        const hasCat = catId && String(catId).trim().length > 0;
        const targetCat = hasCat ? Cat.validCategoryId(catId) : win.activeCat;
        if (win.open && (!hasCat || win.activeCat === targetCat)) {
            win.closeApp();
        } else {
            win.openApp(hasCat ? targetCat : "");
        }
    }

    function closeApp() {
        win.open = false;
        win.menuOpen = false;
        win.confirmReset = false;
    }

    function isOverridden(path) {
        return !!(HyprSettings.overrides && Object.prototype.hasOwnProperty.call(HyprSettings.overrides, path));
    }

    function catOverrideCount(catId) {
        const ov = HyprSettings.overrides || ({});
        if (catId === "rules") return Array.isArray(Config.customWindowRules) ? Config.customWindowRules.length : 0;
        let n = 0;
        for (let i = 0; i < Cat.ITEMS.length; i++) {
            const it = Cat.ITEMS[i];
            if (it.cat === catId && Object.prototype.hasOwnProperty.call(ov, it.path)) n++;
        }
        return n;
    }

    function valueFor(item) {
        if (!item) return null;
        if (item.domain === "config") return Config[item.prop];
        if (item.domain === "themeMode") return Config.autoThemeSchedule ? "auto" : Theme.mode;
        if (item.domain === "nightLight") return NightLight.enabled;
        if (item.domain === "nightLightTemp") return NightLight.temp;
        return HyprSettings[item.prop];
    }

    function applyItemValue(item, val) {
        if (!item) return;
        if (item.domain === "config") {
            HyprSettings.setConfig(item.prop, val, item.title);
        } else if (item.domain === "themeMode") {
            if (val === "auto") {
                HyprSettings.setConfig("autoThemeSchedule", true, "Auto theme schedule");
            } else {
                HyprSettings.setConfig("autoThemeSchedule", false, "Auto theme schedule");
                Theme.setMode(String(val));
            }
        } else if (item.domain === "nightLight") {
            NightLight.setEnabled(!!val);
        } else if (item.domain === "nightLightTemp") {
            const k = parseInt(String(val).replace(/[^0-9]/g, ""), 10);
            if (!isNaN(k)) NightLight.setTemp(k);
        } else {
            HyprSettings.setHypr(item.path, val, item.title);
        }
    }

    function stepItem(item, delta) {
        if (!item) return;
        const cur = valueFor(item);
        if (item.kind === "bool") {
            applyItemValue(item, !cur);
        } else if (item.kind === "int" || item.kind === "float") {
            const next = Math.max(item.min, Math.min(item.max, Number(cur) + delta * item.step));
            const rounded = item.kind === "int" ? Math.round(next) : (Math.round(next * 1000) / 1000);
            applyItemValue(item, rounded);
        } else if (item.kind === "choice" && Array.isArray(item.choices) && item.choices.length > 0) {
            let idx = 0;
            for (let i = 0; i < item.choices.length; i++) {
                if (String(item.choices[i].v) === String(cur)) { idx = i; break; }
            }
            const nextIdx = (idx + (delta >= 0 ? 1 : -1) + item.choices.length) % item.choices.length;
            applyItemValue(item, item.choices[nextIdx].v);
        } else if (item.kind === "string" && Array.isArray(item.presets) && item.presets.length > 0) {
            let idx = item.presets.indexOf(String(cur || ""));
            const nextIdx = (idx + (delta >= 0 ? 1 : -1) + item.presets.length) % item.presets.length;
            applyItemValue(item, item.presets[nextIdx]);
        }
    }

    function toggleSearch() {
        win.searchOpen = !win.searchOpen;
        if (win.searchOpen) {
            if (win.narrowMode) win.narrowSidebarOpen = true;
            Qt.callLater(() => sidebar.focusSearch());
        } else {
            win.searchQuery = "";
            sidebar.clearSearchInput();
            keyScope.forceActiveFocus();
        }
    }

    Component.onDestruction: HyprSettings.markActive(false)

    // Window-level Escape & Backspace shortcuts (work even when child controls hold focus)
    Shortcut {
        sequence: "Escape"
        enabled: win.visible
        onActivated: {
            if (contentPane.isRecordingKeybind) {
                contentPane.cancelKeybindRecording();
                keyScope.forceActiveFocus();
                return;
            }
            if (win.menuOpen) {
                win.menuOpen = false;
                win.confirmReset = false;
                return;
            }
            if (win.isTextInputFocused()) {
                if (win.searchOpen && (win.searchQuery.length > 0 || sidebar.hasSearchFocus)) {
                    win.searchQuery = "";
                    sidebar.clearSearchInput();
                    win.searchOpen = false;
                }
                keyScope.forceActiveFocus();
                return;
            }
            if (contentPane.canGoBackSubPage) {
                contentPane.goBackSubPage();
                return;
            }
            if (win.searchQuery.length > 0) {
                win.searchQuery = "";
                sidebar.clearSearchInput();
                return;
            }
            if (win.searchOpen) {
                win.searchOpen = false;
                return;
            }
            if (win.narrowMode && win.narrowSidebarOpen) {
                win.narrowSidebarOpen = false;
                return;
            }
            win.closeApp();
        }
    }

    Shortcut {
        sequence: "Backspace"
        enabled: win.visible && !win.isTextInputFocused() && !contentPane.isRecordingKeybind
        onActivated: win.goBack()
    }

    Shortcut {
        sequences: ["Alt+Left", "Back"]
        enabled: win.visible && !contentPane.isRecordingKeybind
        onActivated: win.goBack()
    }

    Shortcut {
        sequences: ["Alt+Right", "Forward"]
        enabled: win.visible && !contentPane.isRecordingKeybind
        onActivated: win.goForward()
    }

    // Keyboard shortcuts (GNOME Settings style)
    Item {
        id: keyScope
        anchors.fill: parent
        focus: true

        // Mouse side buttons (browser-style Back / Forward)
        TapHandler {
            acceptedButtons: Qt.BackButton
            onTapped: win.goBack()
        }
        TapHandler {
            acceptedButtons: Qt.ForwardButton
            onTapped: win.goForward()
        }

        Keys.onPressed: (ev) => {
            const ctrl = (ev.modifiers & Qt.ControlModifier) !== 0;
            if (ctrl && ev.key === Qt.Key_F) {
                win.toggleSearch();
                ev.accepted = true;
                return;
            }
            if (ctrl && ev.key === Qt.Key_Z) {
                if (win.historyCount > 0) HyprSettings.undoOne(HyprSettings.history[0].id);
                ev.accepted = true;
                return;
            }
            if (ctrl && ev.key === Qt.Key_R) {
                HyprSettings.reloadHyprland();
                ev.accepted = true;
                return;
            }
            if (ctrl && (ev.key === Qt.Key_W || ev.key === Qt.Key_Q)) {
                win.closeApp();
                ev.accepted = true;
                return;
            }
        }

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // ---- ADAPTIVE M3 NAVIGATION RAIL (medium desktop width 640..860px) ----
            M3NavigationBar {
                id: navRail
                visible: win.railMode
                orientation: "vertical"
                Layout.preferredWidth: 74
                Layout.fillHeight: true
                showLabels: false
                activeId: win.activeCat
                items: Cat.CATEGORIES.map(c => ({
                    id: c.id,
                    icon: c.glyph,
                    label: c.label,
                    badge: ""
                }))
                onSelected: (id) => win.selectCategory(id, true)
            }

            // ---- LEFT NAVIGATION DRAWER (expanded desktop width >= 860px or compact drawer) ----
            SettingsSidebar {
                id: sidebar
                visible: (!win.narrowMode && !win.railMode) || win.narrowSidebarOpen
                Layout.preferredWidth: win.narrowMode ? Math.min(256, Math.round(win.width * 0.72)) : 248
                Layout.fillHeight: true
                activeCat: win.activeCat
                searchQuery: win.searchQuery
                searchOpen: win.searchOpen
                menuOpen: win.menuOpen
                overrideCountFn: win.catOverrideCount
                onCategorySelected: (catId) => win.selectCategory(catId, true)
                onSearchToggled: win.toggleSearch()
                onSearchQueryEdited: (txt) => {
                    win.searchQuery = txt;
                    contentPane.clearItemTarget();
                    contentPane.scrollToTop();
                }
                onMenuToggled: {
                    win.menuOpen = !win.menuOpen;
                    win.confirmReset = false;
                }
            }

            Rectangle {
                visible: sidebar.visible || navRail.visible
                Layout.preferredWidth: 1
                Layout.fillHeight: true
                color: Theme.outline_variant
            }

            // ---- RIGHT CONTENT PANE ----
            SettingsContentPane {
                id: contentPane
                Layout.fillWidth: true
                Layout.fillHeight: true
                activeCat: win.activeCat
                searchQuery: win.searchQuery
                narrowMode: win.narrowMode
                sidebarVisible: sidebar.visible
                showAdvanced: win.showAdvanced
                historyCount: win.historyCount
                canGoBackHistory: win.canGoBackHistory
                canGoForwardHistory: win.canGoForwardHistory
                navDirection: win.navDirection
                navSlideActive: win.navSlideActive
                groupedSections: win.groupedSections
                valueForFn: win.valueFor
                isOverriddenFn: win.isOverridden
                onSidebarToggleRequested: win.narrowSidebarOpen = !win.narrowSidebarOpen
                onNavigateBackRequested: win.goBack()
                onNavigateForwardRequested: win.goForward()
                onPointerSubTabSelected: (tab) => win.selectPointerSubTab(tab)
                onLayoutSubTabSelected: (tab) => win.selectLayoutSubTab(tab)
                onPrivacySubTabSelected: (tab) => win.selectPrivacySubTab(tab)
                onAppsSubTabSelected: (tab) => win.selectAppsSubTab(tab)
                onUndoRequested: if (win.historyCount > 0) HyprSettings.undoOne(HyprSettings.history[0].id)
                onShowAdvancedToggled: win.showAdvanced = !win.showAdvanced
                onItemValueChanged: (item, v) => win.applyItemValue(item, v)
                onItemStepped: (item, d) => win.stepItem(item, d)
                onItemResetRequested: (path) => HyprSettings.resetOneOverride(path)
            }
        }

        // ---- PRIMARY APP MENU POPOVER ----
        MouseArea {
            visible: win.menuOpen
            anchors.fill: parent
            z: 9
            onClicked: {
                win.menuOpen = false;
                win.confirmReset = false;
            }
        }

        M3Menu {
            visible: win.menuOpen
            z: 10
            x: Math.max(8, (sidebar.visible ? sidebar.width : 248) - width - 8)
            y: 48
            width: 232

            M3MenuItem {
                icon: "undo"
                label: win.historyCount > 0 ? ("Undo Last Change (" + win.historyCount + ")") : "Undo Last Change"
                shortcut: "Ctrl+Z"
                enabled: win.historyCount > 0
                onClicked: {
                    if (win.historyCount > 0) HyprSettings.undoOne(HyprSettings.history[0].id);
                    win.menuOpen = false;
                }
            }

            M3MenuItem {
                icon: "refresh"
                label: "Reload Compositor"
                shortcut: "Ctrl+R"
                onClicked: {
                    HyprSettings.reloadHyprland();
                    win.menuOpen = false;
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                Layout.topMargin: 3
                Layout.bottomMargin: 3
                color: Theme.outline_variant
            }

            M3MenuItem {
                icon: "restart_alt"
                label: win.confirmReset
                    ? "Confirm Reset Overrides?"
                    : (win.overrideCount > 0 ? ("Reset Overrides (" + win.overrideCount + ")") : "Reset Overrides")
                danger: true
                enabled: win.overrideCount > 0
                onClicked: {
                    if (!win.confirmReset) {
                        win.confirmReset = true;
                    } else {
                        win.confirmReset = false;
                        win.menuOpen = false;
                        HyprSettings.resetHyprOverrides();
                    }
                }
            }
        }
    }
}
