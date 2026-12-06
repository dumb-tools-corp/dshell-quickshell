import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// General Settings submenu (Bar module layout editor & hidden system tray restore).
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
}
