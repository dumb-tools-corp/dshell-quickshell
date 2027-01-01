import QtQuick
import QtQuick.Layouts
import ".."

// Unified panel header with optional Back navigation (when embedded in SettingsPopup),
// icon, title/subtitle, and a trailing slot for toggles, scan buttons, or status readouts.
RowLayout {
    id: root

    property bool showBack: false
    property string glyph: ""
    property color glyphColor: Theme.compoundBrandFg
    property int glyphSize: 18
    property string title: ""
    property int titleSize: Theme.fontSize
    property string subtitle: ""
    default property alias trailing: trailingRow.data

    signal backClicked()

    Layout.fillWidth: true
    spacing: Theme.spaceMNudge

    BaseIconButton {
        visible: root.showBack
        variant: "standard"
        buttonSize: 28
        iconSize: Theme.sf(15)
        icon: "chevron-left"
        accessibleName: "Back"
        onClicked: root.backClicked()
    }

    Rectangle {
        visible: root.glyph.length > 0
        Layout.preferredWidth: 28
        Layout.preferredHeight: 28
        Layout.alignment: Qt.AlignVCenter
        radius: Theme.controlRadius
        color: Theme.alpha(root.glyphColor, Theme.isDark ? 0.14 : 0.11)

        BaseIcon {
            anchors.centerIn: parent
            icon: root.glyph
            size: Math.max(14, root.glyphSize - 2)
            color: root.glyphColor
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: Theme.spaceXXS

        Text {
            Layout.fillWidth: true
            text: root.title
            elide: Text.ElideRight
            font.family: Theme.fontFamily
            font.pixelSize: root.titleSize
            font.weight: Font.DemiBold
            color: Theme.fg1
        }

        Text {
            visible: root.subtitle.length > 0
            Layout.fillWidth: true
            text: root.subtitle
            elide: Text.ElideRight
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
            color: Theme.fg3
        }
    }

    RowLayout {
        id: trailingRow
        spacing: Theme.spaceSNudge
        Layout.alignment: Qt.AlignVCenter
    }
}
