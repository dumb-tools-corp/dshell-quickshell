import QtQuick
import QtQuick.Layouts
import ".."

// Base UI Horizontal Carousel
// Clean horizontal Flickable with wheel scrolling support and configurable item spacing.
Item {
    id: root

    property alias model: rep.model
    property alias delegate: rep.delegate
    property int itemSpacing: 10
    property int carouselHeight: 112

    Layout.fillWidth: true
    implicitHeight: carouselHeight

    Flickable {
        id: flick
        anchors.fill: parent
        clip: true
        flickableDirection: Flickable.HorizontalFlick
        boundsBehavior: Flickable.StopAtBounds
        contentWidth: row.implicitWidth
        contentHeight: height

        Row {
            id: row
            height: flick.height
            spacing: root.itemSpacing

            Repeater {
                id: rep
            }
        }

        WheelHandler {
            onWheel: (event) => {
                const delta = event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x;
                const maxX = Math.max(0, flick.contentWidth - flick.width);
                flick.contentX = Math.max(0, Math.min(maxX, flick.contentX - delta * 0.7));
            }
        }
    }
}
