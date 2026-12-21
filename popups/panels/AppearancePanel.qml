import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Shared Appearance panel with hub + drill-in sub-pages (hosted in Control Center & AppearancePopup).
ColumnLayout {
    id: root

    property bool showBack: false
    property bool active: false
    property string page: ""          // "" | "presets" | "style" | "window" | "wallpaper"
    signal backClicked()
    signal requestDismiss()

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
        "":        { title: "Appearance",          glyph: "palette",     subtitle: "" },
        presets:   { title: "Theme Presets",       glyph: "palette",     subtitle: "APPEARANCE" },
        style:     { title: "Typography & Motion", glyph: "text_fields", subtitle: "APPEARANCE" },
        window:    { title: "Window & Compositor", glyph: "layers",      subtitle: "HYPRLAND" },
        wallpaper: { title: "Wallpaper & Schedule", glyph: "wallpaper",  subtitle: "APPEARANCE" }
    })

    readonly property string modeValue: Config.autoThemeSchedule ? "auto" : (Theme.isDark ? "dark" : "light")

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
    Component.onDestruction: HyprSettings.markActive(false)

    PanelHeader {
        showBack: root.showBack || root.page !== ""
        glyph: (root.pageMeta[root.page] && root.pageMeta[root.page].glyph) || "palette"
        title: (root.pageMeta[root.page] && root.pageMeta[root.page].title) || "Appearance"
        subtitle: root.page === ""
            ? (Theme.inspiration + " · " + (Config.autoThemeSchedule ? "Auto" : (Theme.isDark ? "Dark" : "Light"))).toUpperCase()
            : ((root.pageMeta[root.page] && root.pageMeta[root.page].subtitle) || "")
        onBackClicked: root.goBack()

        UndoButton {
            accessibleName: "Undo last appearance change"
        }

        IconButton {
            visible: root.page === "" || root.page === "presets"
            glyph: "refresh"
            accessibleName: "Reapply wallpaper palette"
            onClicked: {
                Theme.reapply();
                Notify.status("Reapplying theme palette…");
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
        spacing: 12

        // Quick Theme Mode row: Light | Dark | Auto
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6

            SectionLabel {
                title: "APPEARANCE MODE"
                detail: Config.autoThemeSchedule ? "Auto" : (Theme.isDark ? "Dark" : "Light")
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Repeater {
                    model: [
                        { id: "light", label: "Light", icon: "light_mode" },
                        { id: "dark",  label: "Dark",  icon: "dark_mode" },
                        { id: "auto",  label: "Auto",  icon: "schedule" }
                    ]
                    delegate: Rectangle {
                        id: modePill
                        required property var modelData
                        readonly property bool sel: root.modeValue === modelData.id

                        Layout.fillWidth: true
                        implicitHeight: 32
                        radius: Theme.controlRadius
                        color: sel ? Theme.primary : (modeM.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh)
                        border.width: 1
                        border.color: sel ? Theme.primary : Theme.outline_variant
                        scale: modeM.pressed ? 0.96 : 1.0
                        Accessible.role: Accessible.RadioButton
                        Accessible.checked: sel
                        Accessible.name: modePill.modelData.label + " theme mode"

                        Behavior on scale {
                            NumberAnimation {
                                duration: Theme.motionFastSpatialDuration
                                easing.type: Theme.motionSpatialEasing
                                easing.overshoot: Theme.motionFastOvershoot
                            }
                        }

                        Row {
                            anchors.centerIn: parent
                            spacing: 5
                            M3Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                icon: modePill.modelData.icon
                                size: Theme.fontSize
                                color: modePill.sel ? Theme.on_primary : Theme.primary
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: modePill.modelData.label
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.bold: modePill.sel
                                color: modePill.sel ? Theme.on_primary : Theme.foreground
                            }
                        }

                        MouseArea {
                            id: modeM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                const v = modePill.modelData.id;
                                if (v === "auto") {
                                    HyprSettings.setConfig("autoThemeSchedule", true, "Auto day/night schedule");
                                } else {
                                    HyprSettings.setConfig("autoThemeSchedule", false, "Auto day/night schedule");
                                    Theme.setMode(v);
                                }
                            }
                        }
                    }
                }
            }
        }

        // Grouped drill-in categories
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6

            SectionLabel {
                title: "CUSTOMIZE"
            }

            SectionCard {
                NavRow {
                    glyph: "palette"
                    title: "Theme Presets"
                    shortcut: "P"
                    shortcutActive: root.active && root.page === "" && !root.editingText
                    badge: "14"
                    subtitle: Theme.inspiration + (Config.themeMatchWallpaper ? " · Match wallpaper" : " · Keep wallpaper")
                    onClicked: root.navigate("presets")
                }
                Divider { subtle: true }
                NavRow {
                    glyph: "text_fields"
                    title: "Typography & Motion"
                    shortcut: "T"
                    shortcutActive: root.active && root.page === "" && !root.editingText
                    subtitle: Math.round(Number(Config.fontScale || 1.0) * 100) + "% font scale" + (HyprSettings.animationsEnabled ? " · Animations on" : " · Animations off")
                    onClicked: root.navigate("style")
                }
                Divider { subtle: true }
                NavRow {
                    glyph: "layers"
                    title: "Window & Compositor"
                    shortcut: "W"
                    shortcutActive: root.active && root.page === "" && !root.editingText
                    subtitle: Math.round(Number(HyprSettings.activeOpacity || 0.98) * 100) + "% · Blur "
                        + (!HyprSettings.blurEnabled ? "off" : (HyprSettings.blurSize >= 10 ? "heavy" : "std"))
                        + " · Gaps " + HyprSettings.gapsIn + "/" + HyprSettings.gapsOut
                    onClicked: root.navigate("window")
                }
                Divider { subtle: true }
                NavRow {
                    glyph: "wallpaper"
                    title: "Wallpaper & Schedule"
                    shortcut: "S"
                    shortcutActive: root.active && root.page === "" && !root.editingText
                    subtitle: (Config.wallpaperSlideshowMinutes > 0 ? ("Every " + Config.wallpaperSlideshowMinutes + "m") : "Static")
                        + (Config.autoThemeSchedule ? (" · Auto " + Config.dayThemeHour + "h/" + Config.nightThemeHour + "h") : "")
                    onClicked: root.navigate("wallpaper")
                }
            }
        }
    }

    // Sub-pages
    AppearancePresetsPage { panel: root }
    AppearanceStyleWindowPage { panel: root }
}
