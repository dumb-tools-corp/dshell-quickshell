import QtQuick
import QtQuick.Layouts
import ".."

ColumnLayout {
    id: banners

    property bool showDsearchError: false
    property string dsearchErrorText: ""

    signal startDsearchDaemonRequested()
    signal retryDsearchRequested()

    property real bannerHeight: showDsearchError ? 36 : 0

    visible: showDsearchError || opacity > 0.01
    opacity: showDsearchError ? 1 : 0
    clip: true
    Layout.fillWidth: true
    Layout.preferredHeight: bannerHeight
    Layout.fillHeight: false
    spacing: 0
    Behavior on opacity { NumberAnimation { duration: Theme.durationFaster; easing.type: Theme.easingDecelerate } }
    Behavior on bannerHeight {
        NumberAnimation {
            duration: Theme.durationNormal
            easing.type: Theme.easingDecelerate
        }
    }

    // ---- inline dsearch daemon error / offline warning banner
    Rectangle {
        Layout.fillWidth: true
        Layout.fillHeight: true
        color: Theme.alpha(Theme.warning, 0.14)

        Rectangle {
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            height: Theme.strokeThin
            color: Theme.alpha(Theme.warning, 0.45)
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Theme.spaceM
            anchors.rightMargin: Theme.spaceM
            spacing: Theme.spaceS

            BaseIcon {
                icon: "triangle-alert"
                color: Theme.warning
                size: Theme.sf(14)
            }
            Text {
                Layout.fillWidth: true
                text: banners.dsearchErrorText
                elide: Text.ElideRight
                color: Theme.fg1
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeCaption1
            }
            BaseButton {
                variant: "primary"
                size: "xs"
                label: "Start Daemon"
                onClicked: banners.startDsearchDaemonRequested()
            }
            BaseButton {
                variant: "secondary"
                size: "xs"
                label: "Retry"
                onClicked: banners.retryDsearchRequested()
            }
        }
    }
}
