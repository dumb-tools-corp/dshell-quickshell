import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Bar & Shell Settings submenu (Bar module layout editor, hidden tray restore, desktop & lock options).
ColumnLayout {
    id: root

    property bool showBack: true
    readonly property bool editingText: lockGraceRow.editing
    signal backClicked()

    spacing: 12

    PanelHeader {
        showBack: root.showBack
        glyph: "󰒓"
        title: "Bar Settings"
        onBackClicked: root.backClicked()
    }

    Divider {}

    SectionCard {
        SettingRow {
            label: "Bar style"
            type: "choice"
            value: Config.barStyle
            choices: [
                { val: "classic", label: "Classic" },
                { val: "minimal", label: "Minimal" },
                { val: "sidebar", label: "Sidebar" }
            ]
            onChangedTo: (v) => HyprSettings.setConfig("barStyle", v, "Bar style")
        }
        Divider { subtle: true }
        SettingRow {
            label: Config.barStyle === "sidebar" ? "Sidebar edge" : "Bar position"
            type: "choice"
            value: Config.barStyle === "sidebar" ? Config.sidebarPosition : Config.barPosition
            choices: Config.barStyle === "sidebar"
                ? [ { val: "left", label: "Left" }, { val: "right", label: "Right" } ]
                : [ { val: "top", label: "Top" }, { val: "bottom", label: "Bottom" } ]
            onChangedTo: (v) => {
                if (Config.barStyle === "sidebar") HyprSettings.setConfig("sidebarPosition", v, "Sidebar edge");
                else HyprSettings.setConfig("barPosition", v, "Bar position");
            }
        }
    }

    BarLayoutEditor {
        Layout.fillWidth: true
        showHeader: true
    }

    ColumnLayout {
        visible: Array.isArray(Config.trayHiddenApps) && Config.trayHiddenApps.length > 0
        Layout.fillWidth: true
        spacing: 6

        SectionLabel { title: "HIDDEN TRAY APPS" }

        SectionCard {
            Repeater {
                model: Array.isArray(Config.trayHiddenApps) ? Config.trayHiddenApps : []
                delegate: ColumnLayout {
                    id: hidWrap
                    required property string modelData
                    required property int index
                    Layout.fillWidth: true
                    spacing: 8

                    Divider { subtle: true; visible: index > 0 }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            Layout.fillWidth: true
                            text: hidWrap.modelData
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.foreground
                        }

                        Rectangle {
                            width: 48
                            height: 22
                            radius: Config.cornerRadius
                            Accessible.role: Accessible.Button
                            Accessible.name: "Show " + hidWrap.modelData + " in tray"
                            color: unhideM.containsMouse ? Theme.primary : Theme.surface
                            border.width: 1
                            border.color: unhideM.containsMouse ? Theme.primary : Theme.outline_variant
                            Text {
                                anchors.centerIn: parent
                                text: "Show"
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                                font.bold: true
                                color: unhideM.containsMouse ? Theme.on_primary : Theme.foreground
                            }
                            MouseArea {
                                id: unhideM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Config.unhideTrayApp(hidWrap.modelData)
                            }
                        }
                    }
                }
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        SectionLabel { title: "DESKTOP & OVERLAYS" }

        SectionCard {
            SettingRow {
                label: "Desktop widgets"
                type: "bool"
                value: Config.desktopWidgetsEnabled
                onChangedTo: (v) => Config.set("desktopWidgetsEnabled", v)
            }
            Divider { subtle: true }
            SettingRow {
                label: "Snap widgets to grid"
                type: "bool"
                enabled: Config.desktopWidgetsEnabled
                value: Config.desktopGridSnap
                onChangedTo: (v) => Config.set("desktopGridSnap", v)
            }
            Divider { subtle: true }
            SettingRow {
                label: "Native OSD"
                type: "bool"
                value: Config.nativeOsdEnabled
                onChangedTo: (v) => Config.set("nativeOsdEnabled", v)
            }
            Divider { subtle: true }
            SettingRow {
                label: "Suppress OSD in fullscreen"
                type: "bool"
                enabled: Config.nativeOsdEnabled
                value: Config.osdSuppressFullscreen
                onChangedTo: (v) => Config.set("osdSuppressFullscreen", v)
            }
            Divider { subtle: true }
            SettingRow {
                label: "Window snap overlays"
                type: "bool"
                value: Config.floatSnapEnabled
                onChangedTo: (v) => Config.set("floatSnapEnabled", v)
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        SectionLabel { title: "LOCK SCREEN" }

        SectionCard {
            SettingRow {
                label: "Privacy mode"
                hint: "Hide upcoming events, unread count & media on lock screen"
                type: "bool"
                value: Config.lockScreenPrivacy
                onChangedTo: (v) => Config.set("lockScreenPrivacy", v)
            }
            Divider { subtle: true }
            SettingRow {
                label: "Allow power actions"
                type: "bool"
                value: Config.lockScreenAllowPowerActions
                onChangedTo: (v) => Config.set("lockScreenAllowPowerActions", v)
            }
            Divider { subtle: true }
            SettingRow {
                id: lockGraceRow
                label: "Lock grace period"
                type: "int"
                unit: "s"
                min: 0; max: 300; step: 5
                value: Config.lockScreenGraceSeconds
                onChangedTo: (v) => Config.set("lockScreenGraceSeconds", v)
            }
        }
    }
}
