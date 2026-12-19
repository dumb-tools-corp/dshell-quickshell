import QtQuick
import QtQuick.Layouts
import "../.."
import ".."

// Bar & Shell settings panel with hub + drill-in sub-pages (Bar & Behaviour,
// Bar Elements, Dock, Desktop & Overlays, and Lock Screen).
ColumnLayout {
    id: root

    property bool showBack: true
    property bool active: false
    property string page: ""          // "" | "bar" | "elements" | "dock" | "desktop" | "lock"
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
        if (!active) { page = ""; activeEditor = null; }
    }
    onPageChanged: root.activeEditor = null
    Component.onCompleted: if (active) HyprSettings.markActive(true)

    PanelHeader {
        showBack: root.showBack || root.page !== ""
        glyph: (root.pageMeta[root.page] && root.pageMeta[root.page].glyph) || "dashboard"
        title: (root.pageMeta[root.page] && root.pageMeta[root.page].title) || "Bar & Shell"
        subtitle: root.page === ""
            ? ("BAR · " + Config.barHeight + "PX" + (Config.autoHideBar ? " · AUTO-HIDE" : "")).toUpperCase()
            : ((root.pageMeta[root.page] && root.pageMeta[root.page].subtitle) || "")
        onBackClicked: root.goBack()

        Rectangle {
            visible: HyprSettings.history.length > 0
            implicitWidth: undoRow.implicitWidth + 14
            implicitHeight: 26
            radius: Theme.isExpressive ? 13 : Theme.controlRadius
            color: undoM.containsMouse ? Theme.primaryContainer : Theme.surfaceContainerHigh
            border.width: Theme.isExpressive ? 0 : 1
            border.color: undoM.containsMouse ? Theme.primary : Theme.outline_variant
            Accessible.role: Accessible.Button
            Accessible.name: "Undo last setting change"

            Row {
                id: undoRow
                anchors.centerIn: parent
                spacing: 4
                M3Icon { anchors.verticalCenter: parent.verticalCenter; icon: "undo"; size: Theme.sf(13); color: Theme.primary }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: String(HyprSettings.history.length)
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                    font.bold: true
                    color: undoM.containsMouse && Theme.isExpressive ? Theme.on_primary_container : Theme.foreground
                }
            }

            MouseArea {
                id: undoM
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: if (HyprSettings.history.length > 0) HyprSettings.undoOne(HyprSettings.history[0].id)
            }
        }
    }

    Divider {}

    // =========================================================================
    // HUB VIEW
    // =========================================================================
    ColumnLayout {
        visible: root.page === ""
        Layout.fillWidth: true
        spacing: 6

        SectionLabel { title: "CONFIGURE" }

        SectionCard {
            NavRow {
                glyph: "dashboard"
                title: "Bar & Behaviour"
                subtitle: Config.barHeight + "px"
                    + (Config.barTransparent ? (Config.barDynamicOpacity ? " · Dynamic opacity" : " · Transparent") : " · Solid")
                    + (Config.autoHideBar ? " · Auto-hide" : "")
                onClicked: root.navigate("bar")
            }
            Divider { subtle: true }
            NavRow {
                glyph: "view_quilt"
                title: "Bar Elements"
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
                subtitle: Config.showDock
                    ? ((Config.dockEdgeToEdge
                        ? "Edge-to-edge"
                        : String(Config.dockPosition || "bottom").charAt(0).toUpperCase() + String(Config.dockPosition || "bottom").slice(1)
                            + (Config.dockDisplaceWindows && !Config.dockAutoHide ? " · Reserve space" : " · Overlay"))
                        + (Config.dockAutoHide ? " · Auto-hide" : ""))
                    : "Hidden"
                onClicked: root.navigate("dock")
            }
            Divider { subtle: true }
            NavRow {
                glyph: "widgets"
                title: "Desktop & Overlays"
                subtitle: "Widgets " + (Config.desktopWidgetsEnabled ? "on" : "off")
                    + " · OSD " + (Config.nativeOsdEnabled ? "on" : "off")
                    + " · Snap " + (Config.floatSnapEnabled ? "on" : "off")
                onClicked: root.navigate("desktop")
            }
            Divider { subtle: true }
            NavRow {
                glyph: "lock"
                title: "Lock Screen"
                subtitle: (Config.lockScreenPrivacy ? "Private" : "Standard")
                    + " · " + Config.lockScreenGraceSeconds + "s grace"
                    + (Config.lockScreenAllowPowerActions ? " · Power actions" : "")
                onClicked: root.navigate("lock")
            }
        }
    }

    // Sub-pages
    GeneralBarPage { panel: root }
    GeneralDockPage { panel: root }
    GeneralDesktopLockPage { panel: root }
}
