import QtQuick
import QtQuick.Layouts
import ".."

// Material 3 Expressive Card (m3.material.io/components/cards/overview)
// Variants: "filled" | "elevated" | "outlined"
Rectangle {
    id: root

    property string variant: "filled"
    property bool interactive: false
    property bool selected: false
    property int padding: 14
    property int spacing: 8
    default property alias content: innerCol.data

    signal clicked()

    readonly property bool hovered: interactive && cardMouse.containsMouse && enabled
    readonly property bool pressed: interactive && cardMouse.pressed && enabled

    Layout.fillWidth: true
    implicitHeight: innerCol.implicitHeight + padding * 2
    radius: pressed ? Theme.shapeMedium : Theme.shapeLarge
    clip: true

    color: {
        if (selected) return Theme.primaryContainer;
        if (variant === "elevated") return Theme.surfaceContainerLow;
        if (variant === "outlined") return Theme.surface;
        return Theme.surfaceContainerHigh;
    }
    border.width: selected ? 2 : (variant === "outlined" || !Theme.expressive ? 1 : (Config.highContrast ? 2 : 0))
    border.color: selected ? Theme.primary : Theme.outline_variant

    Behavior on radius {
        NumberAnimation {
            duration: Theme.motionFastSpatialDuration
            easing.type: Theme.motionSpatialEasing
            easing.overshoot: Theme.motionFastOvershoot
        }
    }
    Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

    Rectangle {
        visible: root.interactive
        anchors.fill: parent
        radius: parent.radius
        color: Theme.stateLayer(root.selected ? Theme.on_primary_container : Theme.foreground, root.hovered, root.pressed, root.activeFocus)
        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
    }

    MouseArea {
        id: cardMouse
        anchors.fill: parent
        visible: root.interactive
        enabled: root.interactive && root.enabled
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }

    ColumnLayout {
        id: innerCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: root.padding
        spacing: root.spacing
    }
}
