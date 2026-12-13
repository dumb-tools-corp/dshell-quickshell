import QtQuick
import QtQuick.Layouts
import "../.."
import "../../popups"
import "../../popups/panels"

// Bar Settings tab: Classic (ChromeOS M3 Shelf), Minimal (Standard), and Sidebar (Natural vertical rail)
// + Bar behaviour + improved all-item BarLayoutEditor working across every bar style.
ColumnLayout {
    id: tab

    Layout.fillWidth: true
    spacing: 16

    readonly property var barStyleCards: [
        { id: "classic", label: "Classic", desc: "ChromeOS Material 3 shelf" },
        { id: "minimal", label: "Minimal", desc: "Clean edge-to-edge bar" },
        { id: "sidebar", label: "Sidebar", desc: "Natural vertical bar" }
    ]

    // ---- BAR STYLE PREVIEW CARDS ----
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        SectionLabel {
            title: "BAR STYLE"
            detail: Config.barStyle === "classic" ? "Classic ChromeOS Shelf" : (Config.barStyle === "sidebar" ? "Sidebar" : "Minimal")
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Repeater {
                model: tab.barStyleCards
                delegate: Rectangle {
                    id: bCard
                    required property var modelData
                    readonly property bool sel: Config.barStyle === modelData.id

                    Layout.fillWidth: true
                    implicitHeight: 118
                    radius: Theme.cardRadius
                    color: sel ? (Theme.isExpressive ? Theme.primaryContainer : Theme.alpha(Theme.primary, 0.14))
                               : (bcM.containsMouse ? Theme.surfaceContainerHigh : Theme.surfaceContainer)
                    border.width: sel ? 2 : 1
                    border.color: sel ? Theme.primary : (bcM.containsMouse ? Theme.alpha(Theme.primary, 0.55) : Theme.outline_variant)
                    scale: bcM.pressed ? 0.97 : 1.0
                    Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
                    Behavior on scale { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionFastOvershoot } }

                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 10; spacing: 8

                        Rectangle {
                            Layout.fillWidth: true; Layout.fillHeight: true
                            radius: Theme.isBrutalist ? 0 : 8
                            color: Theme.background
                            border.width: 1; border.color: Theme.alpha(Theme.outline_variant, 0.7); clip: true

                            // CLASSIC: Full-width ChromeOS shelf with centered app icons & right M3 status pill
                            Item {
                                visible: bCard.modelData.id === "classic"
                                anchors.fill: parent

                                Rectangle {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.top: parent.top; anchors.topMargin: 8
                                    width: parent.width - 28; height: 34
                                    radius: Theme.isBrutalist ? 0 : 5
                                    color: Theme.surfaceContainerHigh
                                }

                                Rectangle {
                                    anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                                    height: 15
                                    color: Theme.surfaceContainerHighest

                                    // Left Roman workspaces (frameless)
                                    Row {
                                        anchors.left: parent.left; anchors.leftMargin: 6; anchors.verticalCenter: parent.verticalCenter; spacing: 3
                                        Rectangle { width: 4; height: 4; color: Theme.foreground }
                                        Rectangle { width: 5; height: 4; color: Theme.on_surface_variant; opacity: 0.6 }
                                    }
                                    // Center ChromeOS app icons
                                    Row {
                                        anchors.centerIn: parent; spacing: 4
                                        Rectangle { width: 7; height: 7; radius: Theme.isBrutalist ? 0 : 2; color: Theme.primary }
                                        Rectangle { width: 7; height: 7; radius: Theme.isBrutalist ? 0 : 2; color: Theme.secondary }
                                        Rectangle { width: 7; height: 7; radius: Theme.isBrutalist ? 0 : 2; color: Theme.success }
                                        Rectangle { width: 7; height: 7; radius: Theme.isBrutalist ? 0 : 2; color: Theme.warning }
                                    }
                                    // Right ChromeOS unified status pill
                                    Rectangle {
                                        anchors.right: parent.right; anchors.rightMargin: 4; anchors.verticalCenter: parent.verticalCenter
                                        width: 30; height: 10; radius: Theme.isBrutalist ? 0 : 5
                                        color: Theme.surfaceContainer
                                        Row {
                                            anchors.centerIn: parent; spacing: 2
                                            Rectangle { width: 10; height: 3; radius: 1; color: Theme.foreground }
                                            Rectangle { width: 4; height: 4; radius: 2; color: Theme.primary }
                                        }
                                    }
                                }
                            }

                            // MINIMAL: Original sleek edge-to-edge bar with frameless items
                            Item {
                                visible: bCard.modelData.id === "minimal"
                                anchors.fill: parent

                                Rectangle {
                                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                                    height: 11; color: Theme.surfaceContainerHigh
                                    Row {
                                        anchors.left: parent.left; anchors.leftMargin: 6; anchors.verticalCenter: parent.verticalCenter; spacing: 3
                                        Rectangle { width: 4; height: 4; color: Theme.foreground }
                                        Rectangle { width: 5; height: 4; color: Theme.on_surface_variant; opacity: 0.6 }
                                        Rectangle { width: 6; height: 4; color: Theme.on_surface_variant; opacity: 0.4 }
                                    }
                                    Rectangle { anchors.centerIn: parent; width: 18; height: 3; color: Theme.foreground }
                                    Row {
                                        anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter; spacing: 3
                                        Rectangle { width: 4; height: 3; color: Theme.outline }
                                        Rectangle { width: 5; height: 3; color: Theme.on_surface_variant }
                                    }
                                }
                                Row {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.bottom: parent.bottom; anchors.bottomMargin: 8; spacing: 6
                                    Rectangle { width: 46; height: 34; radius: Theme.isBrutalist ? 0 : 4; color: Theme.surfaceContainerHigh }
                                    Rectangle { width: 46; height: 34; radius: Theme.isBrutalist ? 0 : 4; color: Theme.surfaceContainerHigh }
                                }
                            }

                            // SIDEBAR: Flush vertical natural rail with Roman numerals & frameless icons
                            Item {
                                visible: bCard.modelData.id === "sidebar"
                                anchors.fill: parent

                                Rectangle {
                                    anchors.top: parent.top; anchors.bottom: parent.bottom
                                    anchors.left: Config.sidebarPosition === "right" ? undefined : parent.left
                                    anchors.right: Config.sidebarPosition === "right" ? parent.right : undefined
                                    width: 14; color: Theme.surfaceContainerHigh
                                    Column {
                                        anchors.top: parent.top; anchors.topMargin: 5; anchors.horizontalCenter: parent.horizontalCenter; spacing: 3
                                        Rectangle { width: 5; height: 4; color: Theme.foreground }
                                        Rectangle { width: 5; height: 4; color: Theme.on_surface_variant; opacity: 0.6 }
                                        Rectangle { width: 5; height: 4; color: Theme.on_surface_variant; opacity: 0.4 }
                                    }
                                    Rectangle { anchors.centerIn: parent; width: 6; height: 8; color: Theme.primary }
                                    Column {
                                        anchors.bottom: parent.bottom; anchors.bottomMargin: 5; anchors.horizontalCenter: parent.horizontalCenter; spacing: 3
                                        Rectangle { width: 5; height: 4; color: Theme.on_surface_variant }
                                        Rectangle { width: 5; height: 4; color: Theme.foreground }
                                    }
                                }
                                Row {
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.horizontalCenterOffset: Config.sidebarPosition === "right" ? -8 : 8
                                    spacing: 6
                                    Rectangle { width: 42; height: 40; radius: Theme.isBrutalist ? 0 : 5; color: Theme.surfaceContainerHigh }
                                    Rectangle { width: 42; height: 40; radius: Theme.isBrutalist ? 0 : 5; color: Theme.surfaceContainerHigh }
                                }
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 1
                            Text { Layout.fillWidth: true; text: bCard.modelData.label; font.family: Theme.fontFamily; font.pixelSize: Theme.sf(11); font.bold: true; color: bCard.sel && Theme.isExpressive ? Theme.onPrimaryContainer : Theme.foreground }
                            Text { Layout.fillWidth: true; text: bCard.modelData.desc; elide: Text.ElideRight; font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9); color: bCard.sel && Theme.isExpressive ? Theme.alpha(Theme.onPrimaryContainer, 0.8) : Theme.on_surface_variant }
                        }
                    }

                    MouseArea { id: bcM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: HyprSettings.setConfig("barStyle", bCard.modelData.id, "Bar style") }
                }
            }
        }
    }

    // ---- BAR BEHAVIOUR ----
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        SectionLabel { title: "POSITION & BEHAVIOUR" }

        SectionCard {
            SettingRow {
                label: Config.barStyle === "sidebar" ? "Sidebar edge" : "Bar position"
                type: "choice"
                value: Config.barStyle === "sidebar" ? Config.sidebarPosition : Config.barPosition
                choices: Config.barStyle === "sidebar"
                    ? [{ val: "left", label: "Left" }, { val: "right", label: "Right" }]
                    : [{ val: "top",  label: "Top"  }, { val: "bottom", label: "Bottom" }]
                onChangedTo: (v) => {
                    if (Config.barStyle === "sidebar") HyprSettings.setConfig("sidebarPosition", v, "Sidebar edge");
                    else HyprSettings.setConfig("barPosition", v, "Bar position");
                }
            }

            Divider { subtle: true; visible: Config.barStyle !== "sidebar" }

            SettingRow {
                visible: Config.barStyle !== "sidebar"
                label: "Bar height"
                type: "choice"
                value: Number(Config.barHeight)
                choices: [{ val: 20, label: "Compact" }, { val: 22, label: "Regular" }, { val: 26, label: "Spacious" }]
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

            SettingRow {
                label: "Auto-hide bar"
                type: "bool"
                value: Config.autoHideBar
                onChangedTo: (v) => HyprSettings.setConfig("autoHideBar", v, "Auto-hide bar")
            }

            Divider { subtle: true; visible: Config.barStyle !== "sidebar" }

            SettingRow {
                visible: Config.barStyle !== "sidebar"
                label: "Collapsible system tray"
                type: "bool"
                enabled: Config.barZoneOf("tray") !== ""
                value: Config.barZoneOf("tray") !== "" && Config.trayCollapsible
                onChangedTo: (v) => { if (Config.barZoneOf("tray") !== "") HyprSettings.setConfig("trayCollapsible", v, "Collapsible system tray"); }
            }
        }
    }

    // ---- ALL-ITEM BAR ELEMENTS EDITOR (works for Classic, Minimal, AND Sidebar!) ----
    BarLayoutEditor {
        Layout.fillWidth: true
        showHeader: true
    }
}
