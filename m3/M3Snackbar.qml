import QtQuick
import QtQuick.Layouts
import ".."

// Material 3 Expressive Snackbar (m3.material.io/components/snackbar/overview)
// High-contrast inverseSurface container, shapeMedium corners, inverse_primary action, optional close button.
Rectangle {
    id: root

    property string message: ""
    property string icon: ""
    property string actionLabel: ""
    property bool closable: false
    property bool shown: true

    signal actionClicked()
    signal closeClicked()

    implicitWidth: Math.max(220, Math.min(460, row.implicitWidth + 28))
    implicitHeight: Math.max(44, row.implicitHeight + 16)
    radius: Theme.shapeMedium
    color: Theme.inverseSurface
    opacity: shown ? 1.0 : 0.0
    scale: shown ? 1.0 : 0.94

    Behavior on opacity { NumberAnimation { duration: Theme.motionFastEffectsDuration; easing.type: Easing.OutCubic } }
    Behavior on scale {
        NumberAnimation {
            duration: Theme.motionFastSpatialDuration
            easing.type: Theme.motionSpatialEasing
            easing.overshoot: Theme.motionFastOvershoot
        }
    }

    RowLayout {
        id: row
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 12
        spacing: 10

        M3Icon {
            visible: root.icon.length > 0
            icon: root.icon
            size: Theme.sf(16)
            filled: true
            color: Theme.inverse_primary
        }

        Text {
            Layout.fillWidth: true
            text: root.message
            color: Theme.on_inverse_surface
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.weight: Font.Medium
            wrapMode: Text.WordWrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }

        Rectangle {
            visible: root.actionLabel.length > 0
            implicitWidth: actLbl.implicitWidth + 16
            implicitHeight: 28
            radius: Theme.radiusPill
            color: actM.containsMouse ? Theme.alpha(Theme.inverse_primary, 0.16) : "transparent"

            Text {
                id: actLbl
                anchors.centerIn: parent
                text: root.actionLabel
                color: Theme.inverse_primary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
            }

            MouseArea {
                id: actM
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.actionClicked()
            }
        }

        M3IconButton {
            visible: root.closable
            icon: "close"
            variant: "standard"
            buttonSize: 26
            iconSize: Theme.sf(14)
            accessibleName: "Dismiss"
            onClicked: root.closeClicked()
        }
    }
}
