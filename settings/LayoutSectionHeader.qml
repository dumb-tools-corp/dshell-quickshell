import QtQuick
import QtQuick.Layouts
import ".."

// Clickable collapsible section header for per-layout settings in Windows -> Layout.
Rectangle {
    id: hdr

    property string icon: ""
    property string title: ""
    property string subtitle: ""
    property bool expanded: false
    property bool isDefault: false

    signal toggled()

    Layout.fillWidth: true
    implicitHeight: hdrRow.implicitHeight + 18
    radius: Theme.cardRadius
    color: hdrHover.hovered ? Theme.cardBgHover : Theme.cardBg
    border.width: 1
    border.color: hdr.expanded ? Theme.alpha(Theme.primary, 0.45) : Theme.stroke2
    clip: true

    Behavior on color { ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingDecelerate } }
    Behavior on border.color { ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingDecelerate } }

    HoverHandler { id: hdrHover }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: hdr.toggled()
    }

    RowLayout {
        id: hdrRow
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: 14
        anchors.rightMargin: 12
        spacing: 10

        Rectangle {
            Layout.preferredWidth: 28
            Layout.preferredHeight: 28
            radius: Theme.controlRadius
            color: hdr.expanded ? Theme.alpha(Theme.primary, 0.16) : Theme.surfaceContainerHigh

            BaseIcon {
                anchors.centerIn: parent
                icon: hdr.icon
                size: Theme.sf(15)
                color: hdr.expanded ? Theme.primary : Theme.on_surface_variant
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: hdr.title
                    color: hdr.expanded ? Theme.primary : Theme.fg1
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                }

                Rectangle {
                    visible: hdr.isDefault
                    Layout.preferredWidth: defLbl.implicitWidth + 10
                    Layout.preferredHeight: 18
                    radius: Theme.radiusPill
                    color: Theme.alpha(Theme.primary, 0.14)
                    border.width: 1
                    border.color: Theme.alpha(Theme.primary, 0.35)

                    Text {
                        id: defLbl
                        anchors.centerIn: parent
                        text: "Default"
                        color: Theme.primary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(8)
                        font.bold: true
                    }
                }

                Item { Layout.fillWidth: true }
            }

            Text {
                Layout.fillWidth: true
                text: hdr.subtitle
                color: Theme.fg3
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                elide: Text.ElideRight
            }
        }

        BaseIcon {
            icon: hdr.expanded ? "chevron-up" : "chevron-down"
            size: Theme.sf(16)
            color: hdr.expanded ? Theme.primary : Theme.on_surface_variant
        }
    }
}
