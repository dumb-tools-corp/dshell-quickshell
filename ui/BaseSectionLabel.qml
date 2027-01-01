import QtQuick
import QtQuick.Layouts
import ".."

// Base UI section header with optional right-aligned detail text or trailing controls.
RowLayout {
    id: root

    property string text: ""
    property string title: ""
    property string detail: ""
    property color detailColor: Theme.fg3
    property int maxDetailWidth: 190
    default property alias trailing: trailingSlot.data

    readonly property string _labelText: text.length > 0 ? text : title

    Layout.fillWidth: true
    spacing: Theme.spaceS

    Text {
        visible: root._labelText.length > 0
        text: root._labelText
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeCaption1
        font.weight: Font.DemiBold
        color: Theme.fg3
    }

    Item { Layout.fillWidth: true }

    Text {
        visible: root.detail.length > 0
        text: root.detail
        elide: Text.ElideRight
        Layout.maximumWidth: root.maxDetailWidth
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeCaption2
        color: root.detailColor
    }

    RowLayout {
        id: trailingSlot
        visible: children.length > 0
        spacing: Theme.spaceXS
    }
}
