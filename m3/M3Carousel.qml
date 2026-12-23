import QtQuick
import QtQuick.Layouts
import ".."

// Material 3 Expressive Horizontal Carousel (m3.material.io/components/carousel/overview)
// Smooth horizontal flickable with wheel scrolling, expressive large rounded containers, and peek spacing.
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
