import QtQuick
import QtQuick.Layouts
import ".."

// Material 3 Expressive Menu Item (m3.material.io/components/menus/overview)
Rectangle {
    id: root

    property string icon: ""
    property string label: ""
    property string shortcut: ""
    property string trailingIcon: ""
    property bool selected: false
    property bool danger: false

    signal clicked()

    readonly property bool hovered: itemM.containsMouse && enabled
    readonly property bool pressed: itemM.pressed && enabled
    readonly property color fgColor: danger ? Theme.error : (selected ? Theme.on_primary_container : Theme.foreground)

    Layout.fillWidth: true
    implicitHeight: 36
    opacity: enabled ? 1.0 : 0.42
    radius: pressed ? Theme.pressMorphRadius : (selected ? Theme.radiusPill : Theme.shapeMedium)
    color: selected
        ? (danger ? Theme.alpha(Theme.error, 0.18) : Theme.primaryContainer)
        : "transparent"
    clip: true

    Accessible.role: Accessible.MenuItem
    Accessible.name: label

    Behavior on radius {
        NumberAnimation {
            duration: Theme.motionFastSpatialDuration
            easing.type: Theme.motionSpatialEasing
            easing.overshoot: Theme.motionFastOvershoot
        }
    }
    Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        color: Theme.stateLayer(root.fgColor, root.hovered, root.pressed, false)
        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        spacing: 10

        M3Icon {
            visible: root.icon.length > 0
            icon: root.icon
            size: Theme.sf(15)
            filled: root.selected
            color: root.danger ? Theme.error : (root.selected ? Theme.primary : Theme.on_surface_variant)
        }

        Text {
            Layout.fillWidth: true
            text: root.label
            elide: Text.ElideRight
            color: root.fgColor
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.weight: root.selected ? Font.DemiBold : Font.Normal
        }

        Text {
            visible: root.shortcut.length > 0
            text: root.shortcut
            color: Theme.outline
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(9)
        }

        M3Icon {
            visible: root.trailingIcon.length > 0
            icon: root.trailingIcon
            size: Theme.sf(14)
            color: Theme.on_surface_variant
        }
    }

    MouseArea {
        id: itemM
        anchors.fill: parent
        enabled: root.enabled
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
