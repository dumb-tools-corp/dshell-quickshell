import QtQuick
import ".."

// Material 3 Expressive Checkbox (m3.material.io/components/checkbox/overview)
// 18x18 box with 36x36 circular state layer, 2px outline unchecked, filled primary + spring check/indeterminate mark.
Item {
    id: root

    property bool checked: false
    property bool indeterminate: false
    property string label: ""
    property bool interactive: true

    signal toggled()

    readonly property bool isOn: checked || indeterminate
    readonly property bool hovered: cbMouse.containsMouse && interactive
    readonly property bool pressed: cbMouse.pressed && interactive

    activeFocusOnTab: interactive
    Accessible.role: Accessible.CheckBox
    Accessible.checkable: true
    Accessible.checked: checked
    Accessible.name: label.length > 0 ? label : "Checkbox"

    implicitWidth: cbRow.implicitWidth
    implicitHeight: Math.max(32, cbRow.implicitHeight)
    opacity: interactive ? 1.0 : 0.42

    Keys.onReturnPressed: if (interactive) root.toggled()
    Keys.onSpacePressed: if (interactive) root.toggled()

    Row {
        id: cbRow
        anchors.verticalCenter: parent.verticalCenter
        spacing: root.label.length > 0 ? 8 : 0

        Item {
            width: 32
            height: 32
            anchors.verticalCenter: parent.verticalCenter

            // Circular M3 state layer
            Rectangle {
                anchors.centerIn: parent
                width: 32
                height: 32
                radius: Theme.radiusPill
                color: Theme.stateLayer(root.isOn ? Theme.primary : Theme.foreground, root.hovered, root.pressed, root.activeFocus)
                Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
            }

            // 18x18 checkbox container
            Rectangle {
                anchors.centerIn: parent
                width: 18
                height: 18
                radius: Theme.expressive ? Math.min(4, Theme.shapeExtraSmall) : 0
                color: root.isOn ? Theme.primary : "transparent"
                border.width: root.isOn ? 0 : 2
                border.color: root.isOn ? Theme.primary : Theme.outline
                scale: root.pressed ? 0.90 : 1.0

                Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
                Behavior on scale {
                    NumberAnimation {
                        duration: Theme.motionFastSpatialDuration
                        easing.type: Theme.motionSpatialEasing
                        easing.overshoot: Theme.motionFastOvershoot
                    }
                }

                M3Icon {
                    anchors.centerIn: parent
                    icon: root.indeterminate ? "remove" : "check"
                    size: 13
                    weight: 600
                    color: Theme.on_primary
                    opacity: root.isOn ? 1.0 : 0.0
                    scale: root.isOn ? 1.0 : 0.45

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
        id: cbMouse
        anchors.fill: parent
        enabled: root.interactive
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggled()
    }
}
