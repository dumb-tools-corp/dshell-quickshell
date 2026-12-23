import QtQuick
import QtQuick.Layouts
import ".."

Rectangle {
    id: overlay

    property bool active: false
    property string message: ""

    signal cancelled()
    signal confirmed()

    anchors.fill: parent
    visible: overlay.active || opacity > 0.01
    z: 1000
    color: Qt.rgba(0, 0, 0, 0.58)
    opacity: overlay.active ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Theme.motionFastEffectsDuration; easing.type: Easing.OutCubic } }
    MouseArea { anchors.fill: parent; enabled: overlay.active; onClicked: overlay.cancelled() }

    Rectangle {
        id: confirmCard
        anchors.centerIn: parent
        width: 320
        height: confirmColumn.implicitHeight + 34
        radius: Theme.dialogRadius
        color: Theme.surfaceContainerHigh
        border.width: 1
        border.color: Theme.outline_variant
        scale: overlay.active ? 1 : 0.9
        transform: Translate {
            y: overlay.active ? 0 : 8
            Behavior on y {
                NumberAnimation {
                    duration: Theme.motionDefaultSpatialDuration
                    easing.type: Theme.motionSpatialEasing
                    easing.overshoot: Theme.motionDefaultOvershoot * 0.4
                }
            }
        }
        Behavior on radius { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionFastOvershoot * 0.5 } }
        Behavior on scale {
            NumberAnimation {
                duration: Theme.motionDefaultSpatialDuration
                easing.type: Theme.motionSpatialEasing
                easing.overshoot: Theme.motionDefaultOvershoot
            }
        }
        MouseArea { anchors.fill: parent }

        ColumnLayout {
            id: confirmColumn
            anchors.fill: parent
            anchors.margins: 18
            spacing: 12
            M3Icon {
                Layout.alignment: Qt.AlignHCenter
                icon: "warning"
                size: Math.max(22, Math.round(28 * Config.fontScale))
                color: Theme.warning
            }
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: "Confirm action?"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize
                font.bold: true
                color: Theme.foreground
            }
            Text {
                Layout.fillWidth: true
                text: overlay.message
                wrapMode: Text.WordWrap
                horizontalAlignment: Text.AlignHCenter
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.on_surface_variant
            }
            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: 10
                M3Button {
                    Layout.preferredWidth: 110
                    variant: "tonal"
                    size: "md"
                    label: "Cancel"
                    onClicked: overlay.cancelled()
                }
                M3Button {
                    Layout.preferredWidth: 110
                    variant: "danger"
                    size: "md"
                    label: "Confirm"
                    onClicked: overlay.confirmed()
                }
            }
        }
    }
}
