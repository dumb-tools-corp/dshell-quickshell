import QtQuick
import QtQuick.Layouts
import "../.."
import ".."

// Sub-page of GeneralSettingsPanel: bar height, transparency,
// dynamic opacity, stepped opacity, auto-hide, and collapsible system tray.
ColumnLayout {
    id: pg

    required property var panel

    visible: pg.panel.page === "bar" || pg.panel.singlePage
    Layout.fillWidth: true
    spacing: 12

    readonly property bool dynamicOpacityLocked: Config.barTransparent && Config.barDynamicOpacity
    readonly property real displayedBarOpacity: dynamicOpacityLocked
        ? Number((Theme.barSmartState && Theme.barSmartState.dynamicOpacity !== undefined)
            ? Theme.barSmartState.dynamicOpacity
            : Config.barOpacity)
        : Config.barOpacity

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        SectionLabel { title: "BAR & BEHAVIOUR" }

        SectionCard {
            SettingRow {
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

            Divider { subtle: true }

            SettingRow {
                label: "Transparent bar"
                type: "bool"
                value: Config.barTransparent
                onChangedTo: (next) => {
                    HyprSettings.setConfig("barTransparent", next, "Transparent bar");
                    if (next && Config.barOpacity >= 0.7) HyprSettings.setConfig("barOpacity", 0.0, "Bar opacity");
                    else if (!next && Config.barOpacity < 0.99) HyprSettings.setConfig("barOpacity", 1.0, "Bar opacity");
                }
            }

            Divider { subtle: true }

            SettingRow {
                label: "Dynamic bar opacity"
                type: "bool"
                enabled: Config.barTransparent
                value: Config.barTransparent && Config.barDynamicOpacity
                onChangedTo: (v) => { if (Config.barTransparent) HyprSettings.setConfig("barDynamicOpacity", v, "Dynamic bar opacity"); }
            }

            Divider { subtle: true }

            OpacityStepsRow {
                label: "Bar opacity"
                displayedOpacity: pg.displayedBarOpacity
                locked: pg.dynamicOpacityLocked
                onSelectedOpacity: (v) => {
                    const wantTrans = v < 0.99;
                    Config.set("barOpacity", v);
                    if (Config.barTransparent !== wantTrans) Config.set("barTransparent", wantTrans);
                }
            }
        }
    }
}
