import QtQuick
import QtQuick.Layouts
import ".."

// Base UI Search Bar
// Single-line search input with leading search icon, optional trailing slot, and clear button.
Rectangle {
    id: root

    property alias text: input.text
    property string placeholder: "Search…"
    property string leadingIcon: "search"
    property bool readOnly: false
    property int barHeight: 40
    property int fontSize: Theme.fontSizeSmall
    readonly property alias inputFocus: input.activeFocus
    readonly property alias inputItem: input
    default property alias trailing: trailingSlot.data

    signal edited(string value)
    signal accepted()
    signal cleared()
    signal keyPressed(var ev)

    function forceInputFocus() { input.forceActiveFocus(); }
    function selectAll() { input.selectAll(); }
    function clear() {
        if (input.text.length > 0) {
            input.text = "";
            root.cleared();
        }
    }

    Layout.fillWidth: true
    implicitHeight: barHeight
    radius: Theme.radiusMedium
    color: {
        if (!enabled) return Theme.bgDisabled;
        if (input.activeFocus) return Theme.bg1;
        return barHover.hovered ? Theme.bg2Hover : Theme.bg2;
    }
    border.width: Theme.strokeThin
    border.color: {
        if (!enabled) return Theme.strokeDisabled;
        return barHover.hovered ? Theme.stroke1Hover : Theme.stroke1;
    }
    clip: true

    Behavior on color {
        ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingEasyEase }
    }
    Behavior on border.color {
        ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingEasyEase }
    }

    HoverHandler {
        id: barHover
        enabled: root.enabled
    }

    // Resting bottom bevel accent line
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: Theme.strokeThin
        color: !root.enabled
            ? Theme.strokeDisabled
            : (barHover.hovered ? Theme.strokeAccessibleHover : Theme.strokeAccessible)
        Behavior on color {
            ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingEasyEase }
        }
    }

    // Animated 2px brand bottom focus bar expanding from center
    Rectangle {
        id: focusBar
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: Theme.strokeThick
        color: Theme.compoundBrandStroke
        transform: Scale {
            origin.x: focusBar.width * 0.5
            xScale: input.activeFocus ? 1.0 : 0.0
            Behavior on xScale {
                NumberAnimation {
                    duration: input.activeFocus ? Theme.durationNormal : Theme.durationUltraFast
                    easing.type: input.activeFocus ? Theme.easingDecelerate : Theme.easingAccelerate
                }
            }
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Theme.spaceM
        anchors.rightMargin: Theme.spaceS
        spacing: Theme.spaceS

        BaseIcon {
            icon: root.leadingIcon
            size: Theme.sf(16)
            color: input.activeFocus ? Theme.compoundBrandFg : Theme.fg3
        }

        TextInput {
            id: input
            Layout.fillWidth: true
            verticalAlignment: TextInput.AlignVCenter
            readOnly: root.readOnly
            clip: true
            color: root.enabled ? Theme.fg1 : Theme.fgDisabled
            selectionColor: Theme.alpha(Theme.brandBg, 0.35)
            selectedTextColor: Theme.fg1
            font.family: Theme.fontFamily
            font.pixelSize: root.fontSize
            Accessible.role: Accessible.EditableText
            Accessible.name: root.placeholder

            onTextChanged: root.edited(text)
            onAccepted: root.accepted()
            Keys.onPressed: (ev) => root.keyPressed(ev)

            Text {
                visible: input.text.length === 0
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                elide: Text.ElideRight
                text: root.placeholder
                color: Theme.fg3
                font: input.font
            }
        }

        RowLayout {
            id: trailingSlot
            spacing: Theme.spaceXS
            visible: children.length > 0
        }

        BaseIconButton {
            visible: input.text.length > 0 && !root.readOnly
            icon: "x"
            variant: "standard"
            buttonSize: 26
            iconSize: Theme.sf(13)
            accessibleName: "Clear search"
            onClicked: {
                input.text = "";
                root.cleared();
                input.forceActiveFocus();
            }
        }
    }
}
