import QtQuick
import QtQuick.Layouts
import ".."

// Base UI in-window confirmation dialog for destructive Launcher actions.
Rectangle {
    id: overlay

    property bool active: false
    property string message: ""

    signal cancelled()
    signal confirmed()

    anchors.fill: parent
    visible: overlay.active || opacity > 0.01
    z: 1000
    color: Theme.bgOverlay
    opacity: overlay.active ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Theme.durationFaster; easing.type: Theme.easingDecelerate } }
    MouseArea { anchors.fill: parent; enabled: overlay.active; onClicked: overlay.cancelled() }

    Rectangle {
        id: confirmCard
        anchors.centerIn: parent
        width: 360
        height: confirmColumn.implicitHeight
        radius: Theme.dialogRadius
        color: Theme.bg1
        border.width: Theme.popupBorderWidth
        border.color: Theme.popupBorderColor
        clip: true
        scale: overlay.active ? 1 : 0.96
        transform: Translate {
            y: overlay.active ? 0 : 6
            Behavior on y {
                NumberAnimation {
                    duration: Theme.durationFast
                    easing.type: Theme.easingDecelerate
                }
            }
        }
        Behavior on scale {
            NumberAnimation {
                duration: Theme.durationFast
                easing.type: Theme.easingDecelerate
            }
        }
        MouseArea { anchors.fill: parent }

        ColumnLayout {
            id: confirmColumn
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: 0

            // Upper OS ContentDialog body (left-aligned title + message)
            ColumnLayout {
                Layout.fillWidth: true
                Layout.margins: 20
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    BaseIcon {
                        Layout.alignment: Qt.AlignVCenter
                        icon: "triangle-alert"
                        size: Theme.sf(16)
                        color: Theme.error
                    }

                    Text {
                        Layout.fillWidth: true
                        text: "Confirm action"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSubtitle2
                        font.weight: Font.DemiBold
                        color: Theme.fg1
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: overlay.message
                    wrapMode: Text.WordWrap
                    lineHeight: 1.35
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeBody1
                    color: Theme.fg2
                }
            }

            // Hairline divider
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 1
                color: Theme.stroke2
            }

            // Recessed OS action footer
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: footerRow.implicitHeight + 24
                color: Theme.bg2

                RowLayout {
                    id: footerRow
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 20
                    anchors.rightMargin: 20
                    spacing: 8

                    Item { Layout.fillWidth: true }

                    BaseButton {
                        Layout.minimumWidth: 84
                        variant: "elevated"
                        size: "sm"
                        label: "Cancel"
                        onClicked: overlay.cancelled()
                    }

                    BaseButton {
                        Layout.minimumWidth: 84
                        variant: "danger"
                        size: "sm"
                        label: "Confirm"
                        onClicked: overlay.confirmed()
                    }
                }
            }
        }
    }
}
