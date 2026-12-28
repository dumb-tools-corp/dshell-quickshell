import QtQuick
import QtQuick.Layouts
import ".."

// Unified panel header with optional Back navigation (when embedded in SettingsPopup),
// icon, title/subtitle, and a trailing slot for toggles, scan buttons, or status readouts.
RowLayout {
    id: root

    property bool showBack: false
    property string glyph: ""
    property color glyphColor: Theme.primary
    property int glyphSize: 18
    property string title: ""
    property int titleSize: Theme.fontSize
    property string subtitle: ""
    default property alias trailing: trailingRow.data

    signal backClicked()

    Layout.fillWidth: true
    spacing: 10

    IconButton {
        visible: root.showBack
        glyph: "chevron_left"
        Accessible.role: Accessible.Button
        Accessible.name: "Back"
        onClicked: root.backClicked()
    }

    Rectangle {
        visible: root.glyph.length > 0
        Layout.preferredWidth: 28
        Layout.preferredHeight: 28
        Layout.alignment: Qt.AlignVCenter
        radius: Theme.controlRadius
        color: Theme.alpha(root.glyphColor, 0.14)
        border.width: 1
        border.color: Theme.alpha(root.glyphColor, 0.38)

        M3Icon {
            anchors.centerIn: parent
            icon: root.glyph
            size: Math.max(14, root.glyphSize - 2)
            color: root.glyphColor
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 2

        Text {
            Layout.fillWidth: true
            text: root.title
            elide: Text.ElideRight
            font.family: Theme.fontFamily
            font.pixelSize: root.titleSize
            font.bold: true
            color: Theme.foreground
        }

        Text {
            visible: root.subtitle.length > 0
            Layout.fillWidth: true
            text: root.subtitle
            elide: Text.ElideRight
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
            font.letterSpacing: 1.4
            color: Theme.on_surface_variant
        }
    }

    RowLayout {
        id: trailingRow
        spacing: 6
        Layout.alignment: Qt.AlignVCenter
    }
}
