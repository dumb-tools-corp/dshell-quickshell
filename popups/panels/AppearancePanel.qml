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
        "":        { title: "Appearance",            glyph: "palette",   subtitle: "" },
        presets:   { title: "Theme Presets",         glyph: "palette",   subtitle: "APPEARANCE" },
        style:     { title: "Design Style & Motion", glyph: "style",     subtitle: "APPEARANCE" },
        window:    { title: "Window & Compositor",   glyph: "layers",    subtitle: "HYPRLAND" },
        wallpaper: { title: "Wallpaper & Schedule",  glyph: "wallpaper", subtitle: "APPEARANCE" }
    })

    readonly property string modeValue: Config.autoThemeSchedule ? "auto" : (Theme.isDark ? "dark" : "light")
    readonly property string styleLabel: Config.uiStyle === "expressive" ? "M3 Expressive" : (Config.uiStyle === "subtle" ? "Subtle" : "Brutalist")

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
        glyph: (root.pageMeta[root.page] && root.pageMeta[root.page].glyph) || "palette"
        title: (root.pageMeta[root.page] && root.pageMeta[root.page].title) || "Appearance"
        subtitle: root.page === ""
            ? (Theme.inspiration + " · " + (Config.autoThemeSchedule ? "Auto" : (Theme.isDark ? "Dark" : "Light"))).toUpperCase()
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
            Accessible.name: "Undo last appearance change"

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
                        radius: Theme.isExpressive ? 16 : Theme.controlRadius
                        color: sel ? Theme.primary : (modeM.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh)
                        border.width: Theme.isExpressive && !sel ? 0 : 1
                        border.color: sel ? Theme.primary : Theme.outline_variant
                        scale: modeM.pressed ? 0.96 : 1.0
                        Accessible.role: Accessible.RadioButton
                        Accessible.checked: sel
                        Accessible.name: modePill.modelData.label + " theme mode"

                        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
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
                detail: root.styleLabel
            }

            SectionCard {
                NavRow {
                    glyph: "palette"
                    title: "Theme Presets"
                    badge: "14"
                    subtitle: Theme.inspiration + (Config.themeMatchWallpaper ? " · Match wallpaper" : " · Keep wallpaper")
                    onClicked: root.navigate("presets")
                }
                Divider { subtle: true }
                NavRow {
                    glyph: "style"
                    title: "Design Style & Motion"
                    subtitle: root.styleLabel + " · " + Math.round(Number(Config.fontScale || 1.0) * 100) + "%" + (HyprSettings.animationsEnabled ? " · Springs on" : " · Motion off")
                    onClicked: root.navigate("style")
                }
                Divider { subtle: true }
                NavRow {
                    glyph: "layers"
                    title: "Window & Compositor"
                    subtitle: Math.round(Number(HyprSettings.activeOpacity || 0.98) * 100) + "% · Blur "
                        + (!HyprSettings.blurEnabled ? "off" : (HyprSettings.blurSize >= 10 ? "heavy" : "std"))
                        + " · Gaps " + HyprSettings.gapsIn + "/" + HyprSettings.gapsOut
                    onClicked: root.navigate("window")
                }
                Divider { subtle: true }
                NavRow {
                    glyph: "wallpaper"
                    title: "Wallpaper & Schedule"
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
