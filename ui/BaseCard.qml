import QtQuick
import QtQuick.Layouts
import ".."

// Base UI Card container.
// Variants: "filled" | "elevated" | "outlined" | "subtle"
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
    readonly property string _v: variant.toLowerCase()
    readonly property bool isOutlined: _v === "outlined" || _v === "outline"
    readonly property bool isElevated: _v === "elevated"
    readonly property bool isSubtle: _v === "subtle"

    Layout.fillWidth: true
    implicitHeight: innerCol.implicitHeight + padding * 2
    radius: Theme.cardRadius
    clip: true
    opacity: enabled ? 1.0 : 0.55

    activeFocusOnTab: interactive && enabled
    Accessible.role: interactive ? Accessible.Button : Accessible.Grouping
    Accessible.checked: selected

    color: {
        if (!enabled) return Theme.bgDisabled;
        if (selected) {
            if (isSubtle) return Theme.subtleBgSelected;
            if (isOutlined) return Theme.bg1Selected;
            return Theme.cardBgSelected;
        }
        if (isSubtle) {
            return pressed ? Theme.subtleBgPressed : (hovered ? Theme.subtleBgHover : Theme.subtleBg);
        }
        if (isOutlined) {
            return pressed ? Theme.bg1Pressed : (hovered ? Theme.bg1Hover : Theme.bg1);
        }
        if (isElevated) {
            return pressed ? Theme.bg2Pressed : (hovered ? Theme.bg2Hover : Theme.bg2);
        }
        return pressed ? Theme.cardBgPressed : (hovered ? Theme.cardBgHover : Theme.cardBg);
    }

    border.width: (selected || activeFocus) ? Theme.strokeThick : Theme.strokeThin
    border.color: {
        if (!enabled) return Theme.strokeDisabled;
        if (selected) return Theme.compoundBrandStroke;
        if (activeFocus) return Theme.strokeFocus;
        if (isOutlined) return pressed ? Theme.stroke1Pressed : (hovered ? Theme.stroke1Hover : Theme.stroke1);
        if (isSubtle) return hovered ? Theme.stroke2 : "transparent";
        return Theme.stroke2;
    }

    Behavior on color {
        ColorAnimation {
            duration: Theme.durationFaster
            easing.type: Theme.easingEasyEase
        }
    }
    Behavior on border.color {
        ColorAnimation {
            duration: Theme.durationFaster
            easing.type: Theme.easingEasyEase
        }
    }

    Keys.onReturnPressed: if (interactive && enabled) root.clicked()
    Keys.onSpacePressed: if (interactive && enabled) root.clicked()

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
