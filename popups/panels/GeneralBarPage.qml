import QtQuick
import QtQuick.Layouts
import "../.."
import ".."

// Streamlined Bar appearance sub-page: combines transparent, dynamic opacity,
// and opacity steps into one 3-way Bar Surface selector + Bar Height pills.
ColumnLayout {
    id: pg

    required property var panel

    visible: pg.panel.embeddedInSettings
        ? (pg.panel.activeTab === "bar")
        : (pg.panel.page === "bar")
    Layout.fillWidth: true
    spacing: 12

    readonly property string barSurfaceMode: !Config.barTransparent
        ? "solid"
        : (Config.barDynamicOpacity ? "adaptive" : "transparent")

    function setBarSurfaceMode(mode) {
        const m = String(mode || "solid");
        if (m === "solid") {
            HyprSettings.setConfig("barTransparent", false, "Bar surface: Solid");
            HyprSettings.setConfig("barOpacity", 1.0, "Bar surface: Solid");
        } else if (m === "adaptive") {
            HyprSettings.setConfig("barTransparent", true, "Bar surface: Adaptive");
            HyprSettings.setConfig("barDynamicOpacity", true, "Bar surface: Adaptive");
            if (Config.barOpacity >= 0.7) HyprSettings.setConfig("barOpacity", 0.0, "Bar opacity");
        } else {
            HyprSettings.setConfig("barTransparent", true, "Bar surface: Transparent");
            HyprSettings.setConfig("barDynamicOpacity", false, "Bar surface: Transparent");
            HyprSettings.setConfig("barOpacity", 0.0, "Bar surface: Transparent");
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        BaseSectionLabel {
            title: "TOP BAR"
        }

        SectionCard {

            SettingRow {
                objectName: "setting-item:bar_height"
                label: "Bar height"
                type: "choice"
                value: Number(Config.barHeight)
                choices: [
                    { val: 20, label: "Compact" },
                    { val: 22, label: "Regular" },
                    { val: 26, label: "Spacious" }
                ]
                onChangedTo: (v) => HyprSettings.setConfig("barHeight", v, "Bar height")
            }

            BaseDivider { subtle: true }

            SettingRow {
                objectName: "setting-item:bar_surface"
                label: "Bar surface"
                hint: pg.barSurfaceMode === "adaptive"
                    ? "Automatically adjusts transparency to wallpaper contrast"
                    : (pg.barSurfaceMode === "transparent"
                        ? "Always clear over the wallpaper"
                        : "Opaque themed status bar")
                type: "choice"
                value: pg.barSurfaceMode
                choices: [
                    { val: "solid",       label: "Solid" },
                    { val: "adaptive",    label: "Adaptive" },
                    { val: "transparent", label: "Clear" }
                ]
                onChangedTo: (v) => pg.setBarSurfaceMode(v)
            }
        }
    }
}
