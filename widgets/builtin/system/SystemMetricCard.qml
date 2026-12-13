import QtQuick
import QtQuick.Layouts

// Pure-QML metric meter row (icon, title, optional secondary info, value readout, animated bar)
// for the built-in System Monitor widget. Zero restricted imports.
ColumnLayout {
    id: card

    required property var th
    property var widgetApi: null

    property string icon: ""
    property color iconColor: th.primary
    property string label: ""
    property bool showSecondary: false
    property string secondaryText: ""
    property string valueText: ""
    property color valueColor: th.on_surface_variant
    property bool valueBold: false
    property real valuePixelSize: widgetApi ? widgetApi.sf(10) : 10
    property real percent: 0
    property color barColor: th.primary
    property int barHeight: 5

    Layout.fillWidth: true
    spacing: 3

    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        Text {
            text: card.icon
            color: card.iconColor
            font.family: card.th.fontFamily
            font.pixelSize: card.widgetApi ? card.widgetApi.sf(14) : 14
        }

        Text {
            text: card.label
            color: card.th.foreground
            font.family: card.th.fontFamily
            font.pixelSize: card.th.fontSizeSmall
            font.bold: true
        }

        Item { Layout.fillWidth: true }

        Text {
            visible: card.showSecondary
            text: card.secondaryText
            color: card.th.outline
            font.family: card.th.fontFamily
            font.pixelSize: card.widgetApi ? card.widgetApi.sf(10) : 10
        }

        Text {
            text: card.valueText
            color: card.valueColor
            font.family: card.th.fontFamily
            font.pixelSize: card.valuePixelSize
            font.bold: card.valueBold
        }
    }

    Rectangle {
        Layout.fillWidth: true
        height: card.barHeight
        radius: 2
        color: card.th.surface_variant

        Rectangle {
            width: Math.max(2, parent.width * Math.min(1, card.percent / 100))
            height: parent.height
            radius: 2
            color: card.barColor
            Behavior on width { NumberAnimation { duration: 250; easing.type: Easing.OutQuad } }
        }
    }
}
