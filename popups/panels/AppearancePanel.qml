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
        style:     { title: "Typography & Motion", glyph: "type", subtitle: "APPEARANCE" },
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

    // Hub keyboard shortcuts
    Shortcut {
        sequence: "P"
        enabled: root.active && root.page === "" && !root.editingText
        onActivated: root.navigate("presets")
    }
    Shortcut {
        sequence: "T"
        enabled: root.active && root.page === "" && !root.editingText
        onActivated: root.navigate("style")
    }
    Shortcut {
        sequence: "W"
        enabled: root.active && root.page === "" && !root.editingText
        onActivated: root.navigate("window")
    }
    Shortcut {
        sequence: "S"
        enabled: root.active && root.page === "" && !root.editingText
        onActivated: root.navigate("wallpaper")
    }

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

        BaseIconButton {
            visible: root.page === ""
            variant: "outlined"
            iconSize: Math.max(12, Theme.sf(14))
            icon: "refresh-cw"
            accessibleName: "Reapply wallpaper palette"
            onClicked: {
                Theme.reapply();
                Notify.status("Reapplying theme palette…");
            }
        }
    }

    BaseDivider {}

    // =========================================================================
    // HUB VIEW
    // =========================================================================
    ColumnLayout {
        visible: root.page === ""
        Layout.fillWidth: true
        spacing: 12

        // Mode selector: Light | Dark | Auto + optional hourly schedule pickers
        BaseCard {
            variant: "elevated"
            padding: 14
            spacing: 12

            BaseConnectedButtonGroup {
                Layout.fillWidth: true
                fillWidth: true
                buttonHeight: 36
                showCheckIcon: false
                currentValue: root.modeValue
                options: [
                    { id: "light", label: "Light", icon: "sun" },
                    { id: "dark",  label: "Dark",  icon: "moon" },
                    { id: "auto",  label: "Auto",  icon: "clock" }
                ]
                onSelected: (v) => {
                    const s = String(v);
                    if (s === "auto") {
                        HyprSettings.setConfig("autoThemeSchedule", true, "Auto day/night schedule");
                    } else {
                        HyprSettings.setConfig("autoThemeSchedule", false, "Auto day/night schedule");
                        Theme.setMode(s);
                    }
                }
            }

            RowLayout {
                visible: Config.autoThemeSchedule
                Layout.fillWidth: true
                spacing: 12

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        Layout.fillWidth: true
                        text: "Day / Night"
                        color: Theme.fg1
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: Font.Medium
                    }

                    Text {
                        Layout.fillWidth: true
                        text: Config.dayThemeHour + ":00 light · " + Config.nightThemeHour + ":00 dark"
                        color: Theme.fg3
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        wrapMode: Text.WordWrap
                    }
                }

                BaseScrollField {
                    label: "Day theme hour"
                    fieldWidth: 64
                    fieldHeight: 68
                    currentValue: Config.dayThemeHour
                    values: [5, 6, 7, 8, 9, 10, 11].map(h => ({ value: h, label: h + ":00" }))
                    onValueSelected: (h) => HyprSettings.setConfig("dayThemeHour", Number(h), "Day theme hour")
                }

                BaseScrollField {
                    label: "Night theme hour"
                    fieldWidth: 64
                    fieldHeight: 68
                    currentValue: Config.nightThemeHour
                    values: [16, 17, 18, 19, 20, 21, 22, 23].map(h => ({ value: h, label: h + ":00" }))
                    onValueSelected: (h) => HyprSettings.setConfig("nightThemeHour", Number(h), "Night theme hour")
                }
            }
        }

        // Drill-in customization categories
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.listGap

            BaseListItem {
                position: "first"
                showDivider: true
                interactive: true
                leadingIcon: "palette"
                leadingIconBadge: true
                headline: "Theme Presets"
                supportingText: Theme.inspiration + (Config.themeMatchWallpaper ? " · Match wallpaper" : " · Keep wallpaper")
                onClicked: root.navigate("presets")

                BaseIcon {
                    icon: "chevron-right"
                    size: Theme.sf(16)
                    color: Theme.fg3
                }
            }

            BaseListItem {
                position: "middle"
                showDivider: true
                interactive: true
                leadingIcon: "type"
                leadingIconBadge: true
                headline: "Typography & Motion"
                supportingText: Math.round(Number(Config.fontScale || 1.0) * 100) + "% font scale" + (HyprSettings.animationsEnabled ? " · Animations on" : " · Animations off")
                onClicked: root.navigate("style")

                BaseIcon {
                    icon: "chevron-right"
                    size: Theme.sf(16)
                    color: Theme.fg3
                }
            }

            BaseListItem {
                position: "middle"
                showDivider: true
                interactive: true
                leadingIcon: "layers"
                leadingIconBadge: true
                headline: "Window & Compositor"
                supportingText: Math.round(Number(HyprSettings.activeOpacity || 0.98) * 100) + "% · Blur "
                    + (!HyprSettings.blurEnabled ? "off" : (HyprSettings.blurSize >= 10 ? "heavy" : "std"))
                    + " · Gaps " + HyprSettings.gapsIn + "/" + HyprSettings.gapsOut
                onClicked: root.navigate("window")

                BaseIcon {
                    icon: "chevron-right"
                    size: Theme.sf(16)
                    color: Theme.fg3
                }
            }

            BaseListItem {
                position: "last"
                interactive: true
                leadingIcon: "wallpaper"
                leadingIconBadge: true
                headline: "Wallpaper & Schedule"
                supportingText: (Config.wallpaperSlideshowMinutes > 0 ? ("Every " + Config.wallpaperSlideshowMinutes + "m") : "Static")
                    + (Config.autoThemeSchedule ? (" · Auto " + Config.dayThemeHour + "h/" + Config.nightThemeHour + "h") : "")
                onClicked: root.navigate("wallpaper")

                BaseIcon {
                    icon: "chevron-right"
                    size: Theme.sf(16)
                    color: Theme.fg3
                }
            }
        }
    }

    // Sub-pages
    AppearancePresetsPage { panel: root }
    AppearanceStyleWindowPage { panel: root }
}
