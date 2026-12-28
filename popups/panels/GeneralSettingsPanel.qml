import QtQuick
import QtQuick.Layouts
import "../.."
import ".."
import "../../settings"

// Bar & Shell settings panel with hub + drill-in sub-pages (Bar & Behaviour,
// Bar Elements, Dock, Desktop & Overlays, and Lock Screen).
ColumnLayout {
    id: root

    property bool showBack: true
    property bool embeddedInSettings: false
    property bool active: false
    property string activeTab: "bar"  // "bar" | "dock" (when embeddedInSettings)
    property string page: ""          // "" | "bar" | "elements" | "dock" | "desktop" | "lock"
    // Embedded in the Settings app: tabbed via SettingsContentPane headerbar (Bar | Dock).
    readonly property bool singlePage: root.embeddedInSettings
    readonly property bool advancedVisible: root.showAdvanced || root.localAdvanced
    property bool showAdvanced: false
    property bool localAdvanced: false
    readonly property string subPageTitle: (page !== "" && pageMeta[page]) ? pageMeta[page].title : ""
    signal backClicked()

    property var activeEditor: null
    readonly property bool editingText: activeEditor !== null

    function setEditing(item, isEditing) {
        if (isEditing) root.activeEditor = item;
        else if (root.activeEditor === item) root.activeEditor = null;
    }

    // Directional page transition matching Control Center and LauncherSettingsPanel.
    property int pageDir: 1
    property real pageAnim: 1.0
    NumberAnimation {
        id: pageTransition
        target: root
        property: "pageAnim"
        from: 0.0
        to: 1.0
        duration: 195
        easing.type: Easing.OutCubic
    }

    readonly property var pageMeta: ({
        "":       { title: "Bar & Shell",        glyph: "dashboard",  subtitle: "" },
        bar:      { title: "Bar & Behaviour",    glyph: "dashboard",  subtitle: "BAR & SHELL" },
        elements: { title: "Bar Elements",       glyph: "view_quilt", subtitle: "BAR & SHELL" },
        dock:     { title: "Dock",               glyph: "dock_to_bottom", subtitle: "BAR & SHELL" },
        desktop:  { title: "Desktop & Overlays", glyph: "widgets",    subtitle: "BAR & SHELL" },
        input:    { title: "Input & Accessibility", glyph: "keyboard", subtitle: "BAR & SHELL" },
        lock:     { title: "Lock Screen",        glyph: "lock",       subtitle: "BAR & SHELL" }
    })

    readonly property int activeModuleCount: {
        const b = Config.bar || ({});
        const l = Array.isArray(b.left) ? b.left.length : 0;
        const c = Array.isArray(b.center) ? b.center.length : 0;
        const r = Array.isArray(b.right) ? b.right.length : 0;
        return l + c + r;
    }

    readonly property int hiddenTrayCount: Array.isArray(Config.trayHiddenApps) ? Config.trayHiddenApps.length : 0

    spacing: 12
    transform: Translate { x: Math.round((1.0 - root.pageAnim) * 16 * root.pageDir) }
    opacity: 0.25 + 0.75 * root.pageAnim

    function navigate(id) {
        if (id === root.page) return;
        root.activeEditor = null;
        root.pageDir = (id === "") ? -1 : 1;
        root.page = id;
        pageTransition.restart();
    }

    function goBack() {
        root.activeEditor = null;
        if (root.page !== "") root.navigate("");
        else root.backClicked();
    }

    onActiveChanged: {
        HyprSettings.markActive(active);
        if (!active) { page = ""; activeEditor = null; localAdvanced = false; }
    }
    onPageChanged: {
        root.activeEditor = null;
        if (!root.singlePage && root.page !== "dock") root.localAdvanced = false;
    }
    Component.onCompleted: if (active) HyprSettings.markActive(true)
    Component.onDestruction: HyprSettings.markActive(false)

    PanelHeader {
        visible: !root.embeddedInSettings
        showBack: root.showBack || root.page !== ""
        glyph: (root.pageMeta[root.page] && root.pageMeta[root.page].glyph) || "dashboard"
        title: (root.pageMeta[root.page] && root.pageMeta[root.page].title) || "Bar & Shell"
        subtitle: root.page === ""
            ? ("BAR · " + Config.barHeight + "PX").toUpperCase()
            : ((root.pageMeta[root.page] && root.pageMeta[root.page].subtitle) || "")
        onBackClicked: root.goBack()

        UndoButton {}
    }

    Divider { visible: !root.embeddedInSettings }

    readonly property string barMode: Config.chromeMode === "bar_only" ? "bar_only" : "bar_dock"

    function setBarMode(mode) {
        const m = String(mode || "bar_dock");
        if (m === "bar_only") {
            HyprSettings.setConfig("showDock", false, "Bar mode: Status Bar only");
        } else {
            HyprSettings.setConfig("showDock", true, "Bar mode: Status Bar + Dock");
        }
    }

    // =========================================================================
    // SHARED SHELL BAR & DOCK MODE SELECTOR (compact 2-card visual switcher)
    // =========================================================================
    ShellChromeVisualCard {
        visible: root.embeddedInSettings ? (root.activeTab !== "desktop") : (root.page === "")
        mode: root.barMode
        onModeSelected: (v) => root.setBarMode(v)
    }

    // Embedded Desktop & Alerts visual tab (combines Desktop Widgets, OSD, and Notifications)
    DesktopAlertsVisualCard {
        visible: root.embeddedInSettings && root.activeTab === "desktop"
        showAdvanced: root.advancedVisible
    }

    // =========================================================================
    // HUB VIEW
    // =========================================================================
    ColumnLayout {
        visible: root.page === "" && !root.singlePage
        Layout.fillWidth: true
        spacing: 6

        SectionLabel { title: "CONFIGURE" }

        SectionCard {
            NavRow {
                glyph: "dashboard"
                title: "Bar & Behaviour"
                shortcut: "B"
                shortcutActive: root.active && root.page === "" && !root.editingText
                subtitle: Config.barHeight + "px"
                    + (Config.barTransparent ? (Config.barDynamicOpacity ? " · Dynamic opacity" : " · Transparent") : " · Solid")
                onClicked: root.navigate("bar")
            }
            Divider { subtle: true }
            NavRow {
                glyph: "view_quilt"
                title: "Bar Elements"
                shortcut: "E"
                shortcutActive: root.active && root.page === "" && !root.editingText
                badge: String(root.activeModuleCount)
                subtitle: root.hiddenTrayCount > 0
                    ? ("Edit all zones · " + root.hiddenTrayCount + " hidden tray app" + (root.hiddenTrayCount === 1 ? "" : "s"))
                    : "Add, reorder & move every bar module"
                onClicked: root.navigate("elements")
            }
            Divider { subtle: true }
            NavRow {
                glyph: "dock_to_bottom"
                title: "Dock"
                shortcut: "D"
                shortcutActive: root.active && root.page === "" && !root.editingText
                subtitle: Config.showDock
                    ? ((String(Config.dockStyle || "panel").toLowerCase() === "floating" ? "Floating" : "Panel")
                        + " · " + Config.dockIconSize + "px")
                    : "Disabled (Bar Only)"
                onClicked: root.navigate("dock")
            }
            Divider { subtle: true; visible: !root.embeddedInSettings }
            NavRow {
                visible: !root.embeddedInSettings
                glyph: "widgets"
                title: "Desktop & Overlays"
                shortcut: "O"
                shortcutActive: !root.embeddedInSettings && root.active && root.page === "" && !root.editingText
                subtitle: "Widgets " + (Config.desktopWidgetsEnabled ? "on" : "off")
                    + " · OSD " + (Config.nativeOsdEnabled ? "on" : "off")
                    + " · Snap " + (Config.floatSnapEnabled ? "on" : "off")
                onClicked: root.navigate("desktop")
            }
            Divider { subtle: true; visible: !root.embeddedInSettings }
            NavRow {
                visible: !root.embeddedInSettings
                glyph: "keyboard"
                title: "Input & Accessibility"
                shortcut: "I"
                shortcutActive: !root.embeddedInSettings && root.active && root.page === "" && !root.editingText
                subtitle: (Config.reducedMotion ? "Reduced motion" : "Standard motion")
                    + (Config.highContrast ? " · High contrast" : "")
                    + " · " + String(HyprSettings.kbLayout || "us").toUpperCase()
                onClicked: root.navigate("input")
            }
            Divider { subtle: true; visible: !root.embeddedInSettings }
            NavRow {
                visible: !root.embeddedInSettings
                glyph: "lock"
                title: "Lock Screen"
                shortcut: "L"
                shortcutActive: !root.embeddedInSettings && root.active && root.page === "" && !root.editingText
                subtitle: (Config.lockScreenPrivacy ? "Private" : "Standard")
                    + " · " + Config.lockScreenGraceSeconds + "s grace"
                    + (Config.lockScreenAllowPowerActions ? " · Power actions" : "")
                onClicked: root.navigate("lock")
            }
        }
    }

    // Sub-pages (switched via header tabs when embedded in Settings)
    GeneralBarPage { panel: root }
    GeneralDesktopLockPage { panel: root }
    GeneralDockPage { panel: root }
    GeneralInputAccessibilityPage { panel: root }

    // Popup-only advanced toggle for the Dock sub-page (Settings app uses its
    // shared bottom Advanced Options button in SettingsContentPane).
    M3Button {
        visible: !root.embeddedInSettings && root.page === "dock"
        Layout.alignment: Qt.AlignHCenter
        variant: root.localAdvanced ? "tonal" : "outlined"
        size: "sm"
        icon: root.localAdvanced ? "expand_less" : "expand_more"
        label: root.localAdvanced ? "Hide Advanced Options" : "Show Advanced Options"
        onClicked: root.localAdvanced = !root.localAdvanced
    }
}
