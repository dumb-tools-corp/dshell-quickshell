import QtQuick
import ".."

// Material 3 Expressive Radio Button (m3.material.io/components/radio-button/overview)
// 20x20 outer ring with 2px stroke, spring-animated 10x10 inner dot, 36x36 circular state layer.
Item {
    id: root

    property bool checked: false
    property string label: ""
    property bool interactive: true

    signal clicked()

    readonly property bool hovered: rbMouse.containsMouse && interactive
    readonly property bool pressed: rbMouse.pressed && interactive

    activeFocusOnTab: interactive
    Accessible.role: Accessible.RadioButton
    Accessible.checkable: true
    Accessible.checked: checked
    Accessible.name: label.length > 0 ? label : "Radio button"

    implicitWidth: rbRow.implicitWidth
    implicitHeight: Math.max(32, rbRow.implicitHeight)
    opacity: interactive ? 1.0 : 0.42

    Keys.onReturnPressed: if (interactive) root.clicked()
    Keys.onSpacePressed: if (interactive) root.clicked()

    Row {
        id: rbRow
        anchors.verticalCenter: parent.verticalCenter
        spacing: root.label.length > 0 ? 8 : 0

        Item {
            width: 32
            height: 32
            anchors.verticalCenter: parent.verticalCenter

            Rectangle {
                anchors.centerIn: parent
                width: 32
                height: 32
                radius: Theme.radiusPill
                color: Theme.stateLayer(root.checked ? Theme.primary : Theme.foreground, root.hovered, root.pressed, root.activeFocus)
                Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
            }

            Rectangle {
                anchors.centerIn: parent
                width: 20
                height: 20
                radius: Theme.expressive ? 10 : 0
                color: "transparent"
                border.width: 2
                border.color: root.checked ? Theme.primary : Theme.outline
                scale: root.pressed ? 0.90 : 1.0

                Behavior on border.color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
                Behavior on scale {
                    NumberAnimation {
                        duration: Theme.motionFastSpatialDuration
                        easing.type: Theme.motionSpatialEasing
                        easing.overshoot: Theme.motionFastOvershoot
                    }
                }

                Rectangle {
                    anchors.centerIn: parent
                    width: 10
                    height: 10
                    radius: Theme.expressive ? 5 : 0
                    color: Theme.primary
                    opacity: root.checked ? 1.0 : 0.0
                    scale: root.checked ? 1.0 : 0.2

                    Behavior on opacity { NumberAnimation { duration: Theme.motionFastEffectsDuration } }
                    Behavior on scale {
                        NumberAnimation {
                            duration: Theme.motionFastSpatialDuration
                            easing.type: Theme.motionSpatialEasing
                            easing.overshoot: Theme.motionFastOvershoot
                        }
                    }
                }
            }
        }

        Text {
            visible: root.label.length > 0
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            color: Theme.foreground
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
        }
    }

    MouseArea {
        id: rbMouse
        anchors.fill: parent
        enabled: root.interactive
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
