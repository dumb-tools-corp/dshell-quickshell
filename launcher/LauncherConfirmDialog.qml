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
    visible: overlay.active
    z: 1000
    color: Qt.rgba(0, 0, 0, 0.58)
    opacity: visible ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 130 } }
    MouseArea { anchors.fill: parent; onClicked: overlay.cancelled() }

    Rectangle {
        anchors.centerIn: parent
        width: 320
        height: confirmColumn.implicitHeight + 34
        radius: Theme.popupRadius
        color: Theme.surface
        border.width: 1
        border.color: Theme.outline
        scale: overlay.visible ? 1 : 0.96
        Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        MouseArea { anchors.fill: parent }

        ColumnLayout {
            id: confirmColumn
            anchors.fill: parent
            anchors.margins: 18
            spacing: 12
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: Theme.icon("󰀦")
                font.family: Theme.iconFontFor("󰀦")
                font.pixelSize: Math.max(22, Math.round(28 * Config.fontScale))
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
                Rectangle {
                    Layout.preferredWidth: 100
                    Layout.preferredHeight: 32
                    color: Theme.surface_variant
                    border.width: 1
                    border.color: Theme.outline_variant
                    Text {
                        anchors.centerIn: parent
                        text: "Cancel"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.foreground
                    }
                    MouseArea { anchors.fill: parent; onClicked: overlay.cancelled() }
                }
                Rectangle {
                    Layout.preferredWidth: 100
                    Layout.preferredHeight: 32
                    color: Theme.alpha(Theme.error, 0.18)
                    border.width: 1
                    border.color: Theme.error
                    Text {
                        anchors.centerIn: parent
                        text: "Confirm"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.bold: true
                        color: Theme.error
                    }
                    MouseArea { anchors.fill: parent; onClicked: overlay.confirmed() }
                }
            }
        }
    }
}
