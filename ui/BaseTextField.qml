import QtQuick
import QtQuick.Layouts
import ".."

// Base UI Text Field
// Variants: "outlined" | "outline" (default), "filled" | "filled-darker", "filled-lighter", "underline"
Rectangle {
    id: root

    property string variant: "outlined"
    property alias text: input.text
    property string placeholder: ""
    property string leadingIcon: ""
    property bool error: false
    property bool passwordMode: false
    property int fieldHeight: 36
    readonly property alias inputFocus: input.activeFocus
    readonly property alias inputItem: input
    default property alias trailing: trailingSlot.data

    signal edited(string value)
    signal editingDone()
    signal accepted()

    function forceInputFocus() { input.forceActiveFocus(); }

    readonly property string _v: variant.toLowerCase()
    readonly property bool isUnderline: _v === "underline"
    readonly property bool isFilledDarker: _v === "filled" || _v === "filled-darker"
    readonly property bool isFilledLighter: _v === "filled-lighter"
    readonly property bool isOutline: !isUnderline && !isFilledDarker && !isFilledLighter

    Layout.fillWidth: true
    implicitHeight: fieldHeight
    radius: Theme.windowRounding
    color: {
        if (!enabled) return isUnderline ? "transparent" : Theme.bgDisabled;
        if (isUnderline) return "transparent";
        if (isFilledDarker) return Theme.bg3;
        return Theme.bg1;
    }
    border.width: isOutline ? Theme.strokeThin : 0
    border.color: {
        if (!enabled) return Theme.strokeDisabled;
        if (error) return Theme.error;
        return fieldHover.hovered ? Theme.stroke1Hover : Theme.stroke1;
    }
    opacity: enabled ? 1.0 : 0.6
    clip: true

    Behavior on border.color {
        ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingEasyEase }
    }

    HoverHandler {
        id: fieldHover
        enabled: root.enabled
    }

    // Resting bottom bevel accent line
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: Theme.strokeThin
        color: {
            if (!root.enabled) return Theme.strokeDisabled;
            if (root.error) return Theme.error;
            return fieldHover.hovered ? Theme.strokeAccessibleHover : Theme.strokeAccessible;
        }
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
        color: root.error ? Theme.error : Theme.compoundBrandStroke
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
            visible: root.leadingIcon.length > 0
            icon: root.leadingIcon
            size: Theme.sf(15)
            color: {
                if (!root.enabled) return Theme.fgDisabled;
                if (root.error) return Theme.error;
                return input.activeFocus ? Theme.compoundBrandFg : Theme.fg3;
            }
        }

        TextInput {
            id: input
            Layout.fillWidth: true
            enabled: root.enabled
            verticalAlignment: TextInput.AlignVCenter
            clip: true
            echoMode: root.passwordMode ? TextInput.Password : TextInput.Normal
            color: root.enabled ? Theme.fg1 : Theme.fgDisabled
            selectionColor: Theme.alpha(Theme.brandBg, 0.35)
            selectedTextColor: Theme.fg1
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeBody1
            Accessible.role: Accessible.EditableText
            Accessible.name: root.placeholder

            onTextChanged: root.edited(text)
            onEditingFinished: root.editingDone()
            onAccepted: root.accepted()

            Text {
                visible: input.text.length === 0 && root.placeholder.length > 0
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
    }
}
