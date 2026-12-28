import QtQuick
import QtQuick.Layouts
import ".."

// Segmented preference row used by Windows -> Layout per-layout settings tabs.
Rectangle {
    id: pr

    property string title: ""
    property string desc: ""
    property string listPosition: "single" // "single" | "first" | "middle" | "last"
    property bool highlighted: false
    default property alias control: prControl.data

    Layout.fillWidth: true
    implicitHeight: prRow.implicitHeight + 22
    radius: 0
    color: Theme.surfaceContainer
    border.width: pr.highlighted ? 2 : 1
    border.color: pr.highlighted ? Theme.primary : Theme.outline_variant
    clip: true

    Rectangle {
        anchors.fill: parent
        color: pr.highlighted
            ? Theme.alpha(Theme.primary, 0.14)
            : Theme.stateLayer(Theme.foreground, prHover.hovered, false, false)
        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
    }

    HoverHandler { id: prHover }

    RowLayout {
        id: prRow
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        spacing: 12

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            Text {
                Layout.fillWidth: true
                text: pr.title
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.weight: Font.Medium
                elide: Text.ElideRight
            }

            Text {
                Layout.fillWidth: true
                visible: pr.desc.length > 0
                text: pr.desc
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }
        }

        RowLayout {
            id: prControl
            spacing: 6
        }
    }
}
