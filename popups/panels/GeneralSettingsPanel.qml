import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// General Settings submenu (Bar behaviour, widget visibility, hidden tray restore).
ColumnLayout {
    id: root

    property bool showBack: true
    signal backClicked()

    spacing: 12

    PanelHeader {
        showBack: root.showBack
        glyph: "󰒓"
        title: "General Settings"
        onBackClicked: root.backClicked()
    }

    Divider {}

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 10

        SectionLabel { title: "BEHAVIOUR" }

        RowLayout {
            Layout.fillWidth: true
            Text { Layout.fillWidth: true; text: "Transparent top bar"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.foreground }
            ToggleSwitch {
                checked: Config.barTransparent
                Accessible.name: "Transparent top bar"
                onToggled: {
                    const next = !Config.barTransparent;
                    HyprSettings.setConfig("barTransparent", next, "Transparent bar");
                    if (!next && Config.barSmartContrast) HyprSettings.setConfig("barSmartContrast", false, "Bar auto text color");
                    if (next && Config.barOpacity >= 0.7) HyprSettings.setConfig("barOpacity", 0.0, "Bar opacity");
                    else if (!next && Config.barOpacity < 0.5) HyprSettings.setConfig("barOpacity", 1.0, "Bar opacity");
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Text { Layout.fillWidth: true; text: "Auto-color bar text"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.foreground }
            ToggleSwitch {
                checked: Config.barTransparent && Config.barSmartContrast
                interactive: Config.barTransparent
                Accessible.name: "Auto-color bar text"
                onToggled: if (Config.barTransparent) HyprSettings.setConfig("barSmartContrast", !Config.barSmartContrast, "Bar auto text color")
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Text { Layout.fillWidth: true; text: "Auto-color folder names"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.foreground }
            ToggleSwitch {
                checked: Config.folderSmartContrast
                Accessible.name: "Auto-color folder names"
                onToggled: HyprSettings.setConfig("folderSmartContrast", !Config.folderSmartContrast, "Folder auto text color")
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Text { Layout.fillWidth: true; text: "Auto-hide bar"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.foreground }
            ToggleSwitch {
                checked: Config.autoHideBar
                Accessible.name: "Auto-hide bar"
                onToggled: HyprSettings.setConfig("autoHideBar", !Config.autoHideBar, "Auto-hide bar")
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Text { Layout.fillWidth: true; text: "Keyboard layout on bar"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.foreground }
            ToggleSwitch {
                checked: Config.barZoneOf("keyboard") !== ""
                Accessible.name: "Show keyboard layout on bar"
                onToggled: {
                    if (Config.barZoneOf("keyboard") !== "") Config.barRemoveModule("keyboard");
                    else Config.barAddModule("keyboard", "right");
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Text { Layout.fillWidth: true; text: "Collapsible system tray"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.foreground }
            ToggleSwitch {
                checked: Config.barZoneOf("tray") !== "" && Config.trayCollapsible
                interactive: Config.barZoneOf("tray") !== ""
                Accessible.name: "Collapsible system tray"
                onToggled: {
                    if (Config.barZoneOf("tray") !== "")
                        HyprSettings.setConfig("trayCollapsible", !Config.trayCollapsible, "Collapsible system tray");
                }
            }
        }
    }

    Divider {}

    BarLayoutEditor {
        Layout.fillWidth: true
        showHeader: true
    }

    ColumnLayout {
        visible: Array.isArray(Config.trayHiddenApps) && Config.trayHiddenApps.length > 0
        Layout.fillWidth: true
        spacing: 6

        Divider {}
        SectionLabel { title: "HIDDEN TRAY APPS" }

        Repeater {
            model: Array.isArray(Config.trayHiddenApps) ? Config.trayHiddenApps : []
            delegate: RowLayout {
                id: hidRow
                required property string modelData
                Layout.fillWidth: true
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: hidRow.modelData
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
                    Accessible.name: "Show " + hidRow.modelData + " in tray"
                    color: unhideM.containsMouse ? Theme.primary : Theme.surface_variant
                    border.width: 1
                    border.color: Theme.outline_variant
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
                        onClicked: Config.unhideTrayApp(hidRow.modelData)
                    }
                }
            }
        }
    }

    Divider {}

    FooterButton {
        glyph: "󰒓"
        label: "Open All Settings…"
        onClicked: {
            Quickshell.execDetached(["quickshell", "ipc", "call", "popup", "close"]);
            Quickshell.execDetached(["quickshell", "ipc", "call", "settings", "open"]);
        }
    }
}
