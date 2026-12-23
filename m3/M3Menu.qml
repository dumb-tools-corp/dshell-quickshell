import QtQuick
import QtQuick.Layouts
import ".."

// Material 3 Expressive Menu container (m3.material.io/components/menus/overview)
Rectangle {
    id: root

    property int padding: 6
    property int spacing: 2
    default property alias content: menuCol.data

    implicitWidth: Math.max(180, menuCol.implicitWidth + padding * 2)
    implicitHeight: menuCol.implicitHeight + padding * 2
    radius: Theme.popupRadius
    clip: true
    color: Theme.surfaceContainer
    border.width: Theme.popupBorderWidth
    border.color: Theme.popupBorderColor

    Behavior on radius { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Easing.OutCubic } }

    ColumnLayout {
        id: menuCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: root.padding
        spacing: root.spacing
    }
}
