import QtQuick
import QtQuick.Layouts
import ".."

ColumnLayout {
    id: banners

    property bool showDsearchError: false
    property string dsearchErrorText: ""

    property bool showClipboardStrip: false
    property int pinnedClipsCount: 0

    signal startDsearchDaemonRequested()
    signal retryDsearchRequested()

    visible: showDsearchError || showClipboardStrip
    Layout.fillWidth: true
    Layout.fillHeight: false
    spacing: 0

    // ---- inline dsearch daemon error / offline warning banner
    Rectangle {
        visible: banners.showDsearchError
        Layout.fillWidth: true
        Layout.preferredHeight: 32
        color: Theme.alpha(Theme.warning, 0.14)

        Rectangle {
            anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right
            height: 1; color: Theme.alpha(Theme.warning, 0.45)
        }

        RowLayout {
            anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14; spacing: 8

            M3Icon { icon: "warning"; color: Theme.warning; size: Theme.fontSize }
            Text {
                Layout.fillWidth: true
                text: banners.dsearchErrorText
                elide: Text.ElideRight
                color: Theme.on_surface
                font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
            }
            Rectangle {
                width: startDsLbl.implicitWidth + 14; height: 22; radius: Theme.controlRadius
                color: startDsM.containsMouse ? Theme.primary : Theme.alpha(Theme.primary, 0.18)
                border.width: 1; border.color: Theme.primary
                Text {
                    id: startDsLbl; anchors.centerIn: parent; text: "Start Daemon"
                    color: startDsM.containsMouse ? Theme.on_primary : Theme.primary
                    font.family: Theme.fontFamily; font.pixelSize: Math.max(8, Math.round(9 * Config.fontScale)); font.bold: true
                }
                MouseArea { id: startDsM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: banners.startDsearchDaemonRequested() }
            }
            Rectangle {
                width: retryDsLbl.implicitWidth + 14; height: 22; radius: Theme.controlRadius
                color: retryDsM.containsMouse ? Theme.surfaceContainerHigh : "transparent"
                border.width: 1; border.color: Theme.outline_variant
                Text {
                    id: retryDsLbl; anchors.centerIn: parent; text: "Retry"
                    color: Theme.on_surface; font.family: Theme.fontFamily; font.pixelSize: Math.max(8, Math.round(9 * Config.fontScale))
                }
                MouseArea { id: retryDsM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: banners.retryDsearchRequested() }
            }
        }
    }

    // ---- inline Clipboard shortcuts strip (Incognito removed)
    Rectangle {
        visible: banners.showClipboardStrip
        Layout.fillWidth: true
        Layout.preferredHeight: 28
        color: Theme.alpha(Theme.surfaceContainerHigh, 0.35)

        Rectangle {
            anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right
            height: 1; color: Theme.outline_variant
        }

        RowLayout {
            anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14; spacing: 8

            M3Icon { icon: "content_paste"; color: Theme.primary; size: Theme.fontSizeSmall }
            Text {
                Layout.fillWidth: true
                text: (banners.pinnedClipsCount > 0 ? (banners.pinnedClipsCount + " pinned · ") : "") + "Alt+P Pin · Del Delete · Ctrl+D Clear"
                elide: Text.ElideRight
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily; font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
            }
        }
    }
}
