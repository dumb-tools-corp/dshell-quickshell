import QtQuick
import QtQuick.Layouts
import ".."

// Base UI quick-setting tile: filled with the brand colour when on.
// The body toggles; the optional chevron on the right opens the detailed popup.
// Keyboard-accessible via Tab/arrows, Enter/Space (toggle), and Right (detail submenu).
Rectangle {
    id: root

    property string glyph: ""
    property string title: ""
    property string subtitle: ""
    property bool active: false
    property bool hasDetail: false
    property bool showFocusRing: false
    readonly property bool focusHighlighted: activeFocus && showFocusRing
    signal clicked()
    signal detailClicked()

    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: root.subtitle.length > 0 ? (root.title + ", " + root.subtitle) : root.title
    Layout.fillWidth: true
    Layout.preferredWidth: 1            // equal column widths
    implicitHeight: 52
    radius: Theme.cardRadius
    color: root.active
        ? (bodyMouse.containsMouse ? Theme.brandBgHover : Theme.brandBg)
        : (bodyMouse.containsMouse ? Theme.cardBgHover : Theme.cardBg)
    border.color: focusHighlighted
        ? Theme.strokeFocus
        : (root.active ? Theme.compoundBrandStroke : (bodyMouse.containsMouse ? Theme.stroke1Hover : Theme.stroke2))
    border.width: focusHighlighted ? Theme.strokeThick : Theme.strokeThin

    Behavior on color { ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingEasyEase } }
    Behavior on border.color { ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingEasyEase } }

    Keys.onReturnPressed: (ev) => { ev.accepted = true; root.clicked(); }
    Keys.onEnterPressed: (ev) => { ev.accepted = true; root.clicked(); }
    Keys.onSpacePressed: (ev) => { ev.accepted = true; root.clicked(); }
    Keys.onRightPressed: (ev) => {
        if (root.hasDetail && (ev.modifiers & Qt.ControlModifier)) {
            ev.accepted = true;
            root.detailClicked();
        }
    }

    MouseArea {
        id: bodyMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Theme.spaceM
        anchors.rightMargin: root.hasDetail ? Theme.spaceXS : Theme.spaceMNudge
        spacing: Theme.spaceMNudge

        BaseIcon {
            Layout.preferredWidth: 20
            Layout.alignment: Qt.AlignVCenter
            icon: root.glyph
            size: Theme.sf(17)
            color: root.active ? Theme.fgOnBrand : Theme.compoundBrandFg
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.spaceXXS

            Text {
                Layout.fillWidth: true
                text: root.title
                elide: Text.ElideRight
                font.family: Theme.monoFontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
                color: root.active ? Theme.fgOnBrand : Theme.fg1
            }
            Text {
                Layout.fillWidth: true
                visible: root.subtitle.length > 0
                text: root.subtitle
                elide: Text.ElideRight
                font.family: Theme.monoFontFamily
                font.pixelSize: Theme.sf(10)
                color: root.active ? Theme.alpha(Theme.fgOnBrand, 0.8) : Theme.fg3
            }
        }

        Item {
            visible: root.hasDetail
            Layout.preferredWidth: 28
            Layout.fillHeight: true

            BaseIconButton {
                anchors.centerIn: parent
                buttonSize: 24
                iconSize: Theme.sf(15)
                icon: "chevron-right"
                variant: "transparent"
                opacity: root.active ? 0.9 : 1.0
                onClicked: root.detailClicked()
            }
        }
    }
}
