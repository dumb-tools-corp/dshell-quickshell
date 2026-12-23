import QtQuick
import ".."

// Material 3 Expressive Chip (m3.material.io/components/chips/overview)
// Variants: "assist" | "filter" | "input" | "suggestion"
// Filter chips morph from shapeSmall (unselected) to full pill + primaryContainer + checkmark (selected).
Rectangle {
    id: root

    property string variant: "filter"
    property string label: ""
    property string icon: ""
    property bool selected: false
    property bool closable: variant === "input"
    property int chipHeight: 30

    signal clicked()
    signal closeClicked()

    readonly property bool hovered: chipMouse.containsMouse && enabled
    readonly property bool pressed: chipMouse.pressed && enabled
    readonly property color fgColor: selected ? Theme.on_primary_container : Theme.foreground

    activeFocusOnTab: enabled
    Accessible.role: variant === "filter" ? Accessible.CheckBox : Accessible.Button
    Accessible.checked: selected
    Accessible.name: label

    implicitWidth: chipRow.implicitWidth + (closable ? 18 : 24)
    implicitHeight: chipHeight
    opacity: enabled ? 1.0 : 0.42
    color: selected ? Theme.primaryContainer : Theme.surfaceContainerLow
    border.width: activeFocus ? 2 : (selected && Theme.expressive ? 0 : 1)
    border.color: activeFocus ? Theme.primary : (selected ? Theme.primary : Theme.outline_variant)
    radius: pressed
        ? Theme.pressMorphRadius
        : (selected ? Theme.radiusPill : Theme.shapeSmall)
    clip: true

    Behavior on radius {
        NumberAnimation {
            duration: Theme.motionFastSpatialDuration
            easing.type: Theme.motionSpatialEasing
            easing.overshoot: Theme.motionFastOvershoot
        }
    }
    Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

    Keys.onReturnPressed: if (enabled) root.clicked()
    Keys.onSpacePressed: if (enabled) root.clicked()

    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        color: Theme.stateLayer(root.fgColor, root.hovered, root.pressed, root.activeFocus)
        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
    }

    Row {
        id: chipRow
        anchors.centerIn: parent
        spacing: 5

        M3Icon {
            visible: (root.variant === "filter" && root.selected) || root.icon.length > 0
            anchors.verticalCenter: parent.verticalCenter
            icon: (root.variant === "filter" && root.selected) ? "check" : root.icon
            size: Theme.sf(13)
            filled: root.selected
            color: root.selected ? Theme.primary : Theme.on_surface_variant
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            color: root.fgColor
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
            font.weight: root.selected ? Font.DemiBold : Font.Medium
        }

        Item {
            visible: root.closable
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16

            M3Icon {
                anchors.centerIn: parent
                icon: "close"
                size: Theme.sf(12)
                color: closeM.containsMouse ? Theme.error : Theme.on_surface_variant
            }

            MouseArea {
                id: closeM
                anchors.fill: parent
                anchors.margins: -3
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.closeClicked()
            }
        }
    }

    MouseArea {
        id: chipMouse
        anchors.fill: parent
        anchors.rightMargin: root.closable ? 22 : 0
        enabled: root.enabled
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
