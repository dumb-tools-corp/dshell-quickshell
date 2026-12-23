import QtQuick
import QtQuick.Layouts
import ".."

// Windows 11 / GNOME style quick-setting tile: filled with the accent colour when on.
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
    radius: bodyMouse.pressed
        ? Theme.pressMorphRadius
        : (active ? Theme.radiusPill : Theme.shapeLarge)
    color: active ? (bodyMouse.containsMouse ? Qt.lighter(Theme.primary, 1.1) : Theme.primary)
                  : ((bodyMouse.containsMouse || focusHighlighted) ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh)
    border.color: focusHighlighted ? (active ? Theme.foreground : Theme.primary)
                : (active ? "transparent" : Theme.outline_variant)
    border.width: focusHighlighted ? 2 : 1

    Behavior on radius { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionFastOvershoot } }
    Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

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
        anchors.leftMargin: 12
        anchors.rightMargin: root.hasDetail ? 4 : 10
        spacing: 10

        M3Icon {
            Layout.preferredWidth: 20
            icon: root.glyph
            size: Theme.sf(17)
            color: root.active ? Theme.on_primary : Theme.foreground
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1

            Text {
                Layout.fillWidth: true
                text: root.title
                elide: Text.ElideRight
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
                color: root.active ? Theme.on_primary : Theme.foreground
            }
            Text {
                Layout.fillWidth: true
                visible: root.subtitle.length > 0
                text: root.subtitle
                elide: Text.ElideRight
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                color: root.active ? Theme.alpha(Theme.on_primary, 0.8) : Theme.on_surface_variant
            }
        }

        Item {
            visible: root.hasDetail
            Layout.preferredWidth: 26
            Layout.fillHeight: true

            Rectangle {
                anchors.centerIn: parent
                width: 24
                height: 30
                radius: Theme.radiusPill
                color: detailMouse.containsMouse ? Theme.alpha(Theme.foreground, 0.15) : "transparent"
            }
            M3Icon {
                anchors.centerIn: parent
                icon: "chevron_right"
                size: Theme.sf(15)
                color: root.active ? Theme.on_primary : Theme.on_surface_variant
            }
            MouseArea {
                id: detailMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.detailClicked()
            }
        }
    }
}
