import QtQuick
import QtQuick.Layouts
import ".."

ColumnLayout {
    id: banners

    property bool showDsearchError: false
    property string dsearchErrorText: ""

    signal startDsearchDaemonRequested()
    signal retryDsearchRequested()

    property real bannerHeight: showDsearchError ? 32 : 0

    visible: showDsearchError || opacity > 0.01
    opacity: showDsearchError ? 1 : 0
    clip: true
    Layout.fillWidth: true
    Layout.preferredHeight: bannerHeight
    Layout.fillHeight: false
    spacing: 0
    Behavior on opacity { NumberAnimation { duration: Theme.motionFastEffectsDuration; easing.type: Easing.OutCubic } }
    Behavior on bannerHeight {
        NumberAnimation {
            duration: Theme.motionDefaultSpatialDuration
            easing.type: Theme.motionSpatialEasing
            easing.overshoot: Theme.motionDefaultOvershoot * 0.2
        }
    }

    // ---- inline dsearch daemon error / offline warning banner
    Rectangle {
        Layout.fillWidth: true
        Layout.fillHeight: true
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
}
