import QtQuick
import QtQuick.Layouts
import ".."

ColumnLayout {
    id: banners

    property bool showDsearchError: false
    property string dsearchErrorText: ""

    property bool showClipboardStrip: false
    property bool clipboardPaused: false
    property bool clipboardPauseBusy: false
    property int pinnedClipsCount: 0

    signal startDsearchDaemonRequested()
    signal retryDsearchRequested()
    signal toggleClipboardPauseRequested()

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
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            height: 1
            color: Theme.alpha(Theme.warning, 0.45)
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            spacing: 8

            Text {
                text: "󰀦"
                color: Theme.warning
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize
            }
            Text {
                Layout.fillWidth: true
                text: banners.dsearchErrorText
                elide: Text.ElideRight
                color: Theme.on_surface
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
            }
            Rectangle {
                width: startDsLbl.implicitWidth + 12
                height: 22
                radius: Config.cornerRadius
                color: startDsM.containsMouse ? Theme.primary : Theme.alpha(Theme.primary, 0.18)
                border.width: 1
                border.color: Theme.primary
                Accessible.role: Accessible.Button
                Accessible.name: "Start dsearch daemon"
                Text {
                    id: startDsLbl
                    anchors.centerIn: parent
                    text: "Start Daemon"
                    color: startDsM.containsMouse ? Theme.on_primary : Theme.primary
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.max(8, Math.round(9 * Config.fontScale))
                    font.bold: true
                }
                MouseArea {
                    id: startDsM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: banners.startDsearchDaemonRequested()
                }
            }
            Rectangle {
                width: retryDsLbl.implicitWidth + 12
                height: 22
                radius: Config.cornerRadius
                color: retryDsM.containsMouse ? Theme.surface_variant : "transparent"
                border.width: 1
                border.color: Theme.outline_variant
                Accessible.role: Accessible.Button
                Accessible.name: "Retry search"
                Text {
                    id: retryDsLbl
                    anchors.centerIn: parent
                    text: "Retry"
                    color: Theme.on_surface
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.max(8, Math.round(9 * Config.fontScale))
                }
                MouseArea {
                    id: retryDsM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: banners.retryDsearchRequested()
                }
            }
        }
    }

    // ---- inline Clipboard Incognito / Pause strip
    Rectangle {
        visible: banners.showClipboardStrip
        Layout.fillWidth: true
        Layout.preferredHeight: 30
        color: banners.clipboardPaused ? Theme.alpha(Theme.warning, 0.14) : Theme.alpha(Theme.surface_variant, 0.25)

        Rectangle {
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            height: 1
            color: banners.clipboardPaused ? Theme.alpha(Theme.warning, 0.45) : Theme.outline_variant
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            spacing: 8

            Text {
                text: banners.clipboardPaused ? "󰈉" : "󰅌"
                color: banners.clipboardPaused ? Theme.warning : Theme.primary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
            }
            Text {
                Layout.fillWidth: true
                text: banners.clipboardPaused
                    ? "Incognito active · new copies are not recorded"
                    : ((banners.pinnedClipsCount > 0 ? (banners.pinnedClipsCount + " pinned · ") : "") + "Alt+P Pin · Del Delete · Ctrl+D Clear")
                elide: Text.ElideRight
                color: banners.clipboardPaused ? Theme.on_surface : Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                font.bold: banners.clipboardPaused
            }
            Rectangle {
                width: clipPauseLbl.implicitWidth + 14
                height: 22
                radius: Config.cornerRadius
                color: banners.clipboardPaused
                    ? (clipPauseM.containsMouse ? Theme.warning : Theme.alpha(Theme.warning, 0.22))
                    : (clipPauseM.containsMouse ? Theme.surface_variant : "transparent")
                border.width: 1
                border.color: banners.clipboardPaused ? Theme.warning : Theme.outline_variant
                Accessible.role: Accessible.Button
                Accessible.name: banners.clipboardPaused ? "Resume clipboard recording" : "Pause clipboard recording (Incognito)"
                Text {
                    id: clipPauseLbl
                    anchors.centerIn: parent
                    text: banners.clipboardPauseBusy
                        ? "Updating…"
                        : (banners.clipboardPaused ? "󰐊 Resume (^I)" : "󰏤 Pause / Incognito (^I)")
                    color: banners.clipboardPaused
                        ? (clipPauseM.containsMouse ? Theme.on_warning : Theme.warning)
                        : Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.max(8, Math.round(9 * Config.fontScale))
                    font.bold: banners.clipboardPaused
                }
                MouseArea {
                    id: clipPauseM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: banners.toggleClipboardPauseRequested()
                }
            }
        }
    }
}
