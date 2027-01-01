import QtQuick
import ".."

// Base UI radio button with circular indicator and optional label.
Item {
    id: root

    property bool checked: false
    property string label: ""
    property bool interactive: true

    signal clicked()

    readonly property bool hovered: rbMouse.containsMouse && interactive
    readonly property bool pressed: rbMouse.pressed && interactive

    readonly property color ringColor: {
        if (!root.interactive) return Theme.strokeDisabled;
        if (root.checked) return root.pressed ? Theme.compoundBrandStrokePressed : (root.hovered ? Theme.compoundBrandStrokeHover : Theme.compoundBrandStroke);
        return root.pressed ? Theme.strokeAccessiblePressed : (root.hovered ? Theme.strokeAccessibleHover : Theme.strokeAccessible);
    }
    readonly property color dotColor: {
        if (!root.interactive) return Theme.fgDisabled;
        return root.pressed ? Theme.compoundBrandFgPressed : (root.hovered ? Theme.compoundBrandFgHover : Theme.compoundBrandFg);
    }
    readonly property color labelColor: {
        if (!root.interactive) return Theme.fgDisabled;
        if (root.checked || root.pressed) return Theme.fg1;
        return root.hovered ? Theme.fg2 : Theme.fg3;
    }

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
        spacing: root.label.length > 0 ? Theme.spaceS : 0

        Item {
            width: 32
            height: 32
            anchors.verticalCenter: parent.verticalCenter

            Rectangle {
                anchors.centerIn: parent
                width: 16 + Theme.spaceXS
                height: 16 + Theme.spaceXS
                radius: Theme.radiusCircular
                color: "transparent"
                border.width: Theme.strokeThick
                border.color: Theme.strokeFocus
                visible: root.activeFocus
                z: 2
            }

            Rectangle {
                anchors.centerIn: parent
                width: 16
                height: 16
                radius: Theme.radiusCircular
                color: "transparent"
                border.width: Theme.strokeThin
                border.color: root.ringColor

                Rectangle {
                    anchors.centerIn: parent
                    width: 16
                    height: 16
                    radius: Theme.radiusCircular
                    color: root.dotColor
                    opacity: root.checked ? 1.0 : 0.0
                    scale: root.checked ? 0.625 : 0.2

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.durationFaster
                            easing.type: Theme.easingEasyEase
                        }
                    }
                    Behavior on opacity {
                        NumberAnimation {
                            duration: Theme.durationFaster
                            easing.type: Theme.easingEasyEase
                        }
                    }
                    Behavior on scale {
                        NumberAnimation {
                            duration: Theme.durationFaster
                            easing.type: Theme.easingEasyEase
                        }
                    }
                }
            }
        }

        Text {
            visible: root.label.length > 0
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            color: root.labelColor
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeBody1

            Behavior on color {
                ColorAnimation {
                    duration: Theme.durationFaster
                    easing.type: Theme.easingEasyEase
                }
            }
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
