import QtQuick
import QtQuick.Layouts
import "../.."
import ".."

// Sub-page of GeneralSettingsPanel: bar height, transparency,
// dynamic opacity, stepped opacity, auto-hide, and collapsible system tray.
ColumnLayout {
    id: pg

    required property var panel

    visible: pg.panel.page === "bar"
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

            RowLayout {
                Layout.fillWidth: true
                spacing: 4

                Text {
                    Layout.fillWidth: true
                    text: "Bar opacity"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    color: pg.dynamicOpacityLocked ? Theme.on_surface_variant : Theme.foreground
                }

                Repeater {
                    model: [
                        { val: 0.0,  min: -1.0,  max: 0.175, label: "0%" },
                        { val: 0.35, min: 0.175, max: 0.525, label: "35%" },
                        { val: 0.7,  min: 0.525, max: 0.85,  label: "70%" },
                        { val: 1.0,  min: 0.85,  max: 2.0,   label: "100%" }
                    ]
                    delegate: Rectangle {
                        id: opPill
                        required property var modelData
                        readonly property bool sel: pg.displayedBarOpacity >= modelData.min && pg.displayedBarOpacity < modelData.max
                        implicitWidth: Math.max(36, opLbl.implicitWidth + 10)
                        implicitHeight: 24
                        radius: Theme.radiusPill
                        opacity: pg.dynamicOpacityLocked ? (sel ? 0.85 : 0.45) : 1.0
                        color: pg.dynamicOpacityLocked
                            ? (sel ? Theme.surface_variant : Theme.surface)
                            : (sel ? Theme.primary : (opM.containsMouse ? Theme.surfaceContainerHighest : Theme.surface))
                        border.width: 1
                        border.color: pg.dynamicOpacityLocked
                            ? (sel ? Theme.on_surface_variant : Theme.outline_variant)
                            : (sel ? Theme.primary : Theme.outline_variant)
                        Accessible.role: Accessible.Button
                        Accessible.name: "Bar opacity " + opPill.modelData.label

                        Behavior on color { ColorAnimation { duration: 120 } }
                        Behavior on opacity { NumberAnimation { duration: 120 } }

                        Text {
                            id: opLbl
                            anchors.centerIn: parent
                            text: opPill.modelData.label
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            font.bold: opPill.sel
                            color: pg.dynamicOpacityLocked
                                ? (opPill.sel ? Theme.foreground : Theme.on_surface_variant)
                                : (opPill.sel ? Theme.on_primary : Theme.foreground)
                        }

                        MouseArea {
                            id: opM
                            anchors.fill: parent
                            enabled: !pg.dynamicOpacityLocked
                            hoverEnabled: !pg.dynamicOpacityLocked
                            cursorShape: pg.dynamicOpacityLocked ? Qt.ArrowCursor : Qt.PointingHandCursor
                            onClicked: {
                                const v = opPill.modelData.val;
                                const wantTrans = v < 0.99;
                                Config.set("barOpacity", v);
                                if (Config.barTransparent !== wantTrans) Config.set("barTransparent", wantTrans);
                            }
                        }
                    }
                }
            }

            Divider { subtle: true }

            SettingRow {
                label: "Auto-hide bar"
                type: "bool"
                value: Config.autoHideBar
                onChangedTo: (v) => HyprSettings.setConfig("autoHideBar", v, "Auto-hide bar")
            }

            Divider { subtle: true }

            SettingRow {
                label: "Collapsible system tray"
                type: "bool"
                enabled: Config.barZoneOf("tray") !== ""
                value: Config.barZoneOf("tray") !== "" && Config.trayCollapsible
                onChangedTo: (v) => {
                    if (Config.barZoneOf("tray") !== "")
                        HyprSettings.setConfig("trayCollapsible", v, "Collapsible system tray");
                }
            }
        }
    }
}
