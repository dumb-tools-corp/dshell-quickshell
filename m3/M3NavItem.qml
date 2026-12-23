import QtQuick
import QtQuick.Layouts
import ".."

// Material 3 Expressive Navigation Drawer Item (m3.material.io/components/navigation-drawer/overview)
// Full-pill active indicator in primaryContainer, filled active icon, bold active label, pill badge.
Rectangle {
    id: root

    property string icon: ""
    property string label: ""
    property bool selected: false
    property string badge: ""

    signal clicked()

    readonly property bool hovered: navM.containsMouse && enabled
    readonly property bool pressed: navM.pressed && enabled

    Layout.fillWidth: true
    implicitHeight: 38
    radius: pressed ? Theme.pressMorphRadius : Theme.navRadius
    color: selected ? Theme.primaryContainer : "transparent"
    clip: true

    activeFocusOnTab: enabled
    Accessible.role: Accessible.ListItem
    Accessible.name: label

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

    // M3 State Layer
    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        color: Theme.stateLayer(root.selected ? Theme.on_primary_container : Theme.foreground, root.hovered, root.pressed, root.activeFocus)
        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
    }

    // Brutalist 0px accent bar (strictly hidden in M3 Expressive mode)
    Rectangle {
        visible: root.selected && Theme.navAccentBar
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: 2
        color: Theme.primary
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        spacing: 10

        M3Icon {
            icon: root.icon
            size: Theme.sf(16)
            filled: root.selected
            color: root.selected ? Theme.primary : Theme.on_surface_variant
        }

        Text {
            Layout.fillWidth: true
            text: root.label
            elide: Text.ElideRight
            color: root.selected ? Theme.on_primary_container : Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.weight: root.selected ? Font.DemiBold : Font.Normal
        }

        Rectangle {
            visible: root.badge.length > 0
            implicitWidth: Math.max(18, badgeLbl.implicitWidth + 10)
            implicitHeight: 18
            radius: Theme.radiusPill
            color: root.selected ? Theme.primary : Theme.surfaceContainerHighest

            Text {
                id: badgeLbl
                anchors.centerIn: parent
                text: root.badge
                color: root.selected ? Theme.on_primary : Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(8)
                font.bold: true
            }
        }
    }

    MouseArea {
        id: navM
        anchors.fill: parent
        enabled: root.enabled
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
