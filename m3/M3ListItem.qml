import QtQuick
import QtQuick.Layouts
import ".."

// Material 3 Expressive Segmented List Item (m3.material.io/components/lists/overview)
// Segmented lists separate items with a 2px gap (`Theme.listGap`):
// - "single": all four corners use Theme.listOuterRadius
// - "first":  top corners outer, bottom corners inner (4px)
// - "middle": all four corners inner (4px)
// - "last":   top corners inner (4px), bottom corners outer
// Selected or pressed items smoothly morph their corners via M3 Expressive spatial springs.
Rectangle {
    id: root

    property string position: "single" // "single" | "first" | "middle" | "last"
    property string headline: ""
    property string supportingText: ""
    property string overline: ""
    property string leadingIcon: ""
    property color leadingIconColor: selected ? Theme.on_primary_container : Theme.primary
    property bool leadingIconBadge: false
    property bool interactive: false
    property bool selected: false
    property bool showDivider: false
    property int padX: 16
    property int padY: 12
    default property alias trailing: trailingSlot.data

    signal clicked()
    signal rightClicked()

    readonly property bool hovered: (interactive ? itemMouse.containsMouse : itemHover.hovered) && enabled
    readonly property bool pressed: interactive && itemMouse.pressed && enabled

    Layout.fillWidth: true
    implicitHeight: Math.max(48, bodyRow.implicitHeight + padY * 2)
    opacity: enabled ? 1.0 : 0.42
    radius: 0

    color: selected ? Theme.primaryContainer : Theme.surfaceContainer
    border.width: activeFocus ? 2 : 1
    border.color: activeFocus
        ? Theme.primary
        : (selected ? Theme.alpha(Theme.primary, 0.38) : Theme.outline_variant)
    clip: true

    activeFocusOnTab: interactive && enabled
    Accessible.role: Accessible.ListItem
    Accessible.name: headline + (supportingText.length > 0 ? (", " + supportingText) : "")

    Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

    Keys.onReturnPressed: if (interactive && enabled) root.clicked()
    Keys.onSpacePressed: if (interactive && enabled) root.clicked()

    // State Layer
    Rectangle {
        anchors.fill: parent
        color: Theme.stateLayer(root.selected ? Theme.on_primary_container : Theme.foreground, root.hovered, root.pressed, root.activeFocus)
        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
    }

    // Brutalist hairline divider when requested
    Rectangle {
        visible: root.showDivider && (root.position === "first" || root.position === "middle")
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: root.padX
        anchors.rightMargin: root.padX
        height: 1
        color: Theme.alpha(Theme.outline_variant, 0.7)
    }

    HoverHandler {
        id: itemHover
        enabled: !root.interactive
    }

    MouseArea {
        id: itemMouse
        anchors.fill: parent
        visible: root.interactive
        enabled: root.interactive && root.enabled
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: (m) => {
            if (m.button === Qt.RightButton) root.rightClicked();
            else root.clicked();
        }
    }

    RowLayout {
        id: bodyRow
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: root.padX
        anchors.rightMargin: root.padX
        spacing: 14

        Rectangle {
            visible: root.leadingIcon.length > 0 && root.leadingIconBadge
            Layout.preferredWidth: 32
            Layout.preferredHeight: 32
            radius: 0
            color: root.selected ? Theme.primary : Theme.surfaceContainerHigh
            border.width: 0

            M3Icon {
                anchors.fill: parent
                icon: root.leadingIcon
                size: Theme.sf(16)
                filled: root.selected
                color: root.selected ? Theme.on_primary : root.leadingIconColor
            }
        }

        M3Icon {
            visible: root.leadingIcon.length > 0 && !root.leadingIconBadge
            icon: root.leadingIcon
            size: Theme.sf(18)
            filled: root.selected
            color: root.leadingIconColor
        }

        ColumnLayout {
            visible: root.headline.length > 0 || root.supportingText.length > 0 || root.overline.length > 0
            Layout.fillWidth: true
            spacing: 2

            Text {
                visible: root.overline.length > 0
                Layout.fillWidth: true
                text: root.overline
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(9)
                font.weight: Font.DemiBold
                font.letterSpacing: 0.6
                elide: Text.ElideRight
            }

            Text {
                visible: root.headline.length > 0
                Layout.fillWidth: true
                text: root.headline
                color: root.selected ? Theme.on_primary_container : Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize
                font.weight: Font.Medium
                elide: Text.ElideRight
            }

            Text {
                visible: root.supportingText.length > 0
                Layout.fillWidth: true
                text: root.supportingText
                color: root.selected ? Theme.alpha(Theme.on_primary_container, 0.85) : Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }
        }

        RowLayout {
            id: trailingSlot
            spacing: 6
            visible: children.length > 0
        }
    }
}
