import QtQuick
import ".."

// Single-row OSD pill for volume & brightness: crisp icon, progress bar, and level readout.
Item {
    id: osdRoot

    required property bool hasValue
    required property bool isMutedOsd
    required property bool hasIcon
    required property int accentPx
    required property int borderPx
    required property string icon
    required property string glyph
    required property int urgency
    required property real value
    required property string fontFamily

    readonly property bool showPct: osdRoot.hasValue || osdRoot.isMutedOsd
    readonly property int padX: 14
    readonly property int iconSize: 24
    readonly property int pctWidth: showPct ? 38 : 0
    readonly property int pctGap: showPct ? 10 : 0
    readonly property int barLeft: osdRoot.accentPx + padX + (osdRoot.hasIcon ? iconSize + 12 : 0)
    readonly property int barRight: osdRoot.borderPx + padX + pctWidth + pctGap

    Image {
        visible: osdRoot.icon.length > 0
        x: osdRoot.accentPx + osdRoot.padX
        anchors.verticalCenter: parent.verticalCenter
        width: osdRoot.iconSize
        height: osdRoot.iconSize
        source: osdRoot.icon
        sourceSize: Qt.size(osdRoot.iconSize * 2, osdRoot.iconSize * 2)
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        cache: false
        smooth: true
    }

    M3Icon {
        visible: osdRoot.glyph.length > 0 && osdRoot.icon.length === 0
        x: osdRoot.accentPx + osdRoot.padX
        anchors.verticalCenter: parent.verticalCenter
        width: osdRoot.iconSize
        height: osdRoot.iconSize
        icon: osdRoot.glyph
        size: Theme.sf(18)
        color: osdRoot.isMutedOsd ? Theme.outline
             : osdRoot.urgency === 2 ? Theme.error
             : (osdRoot.hasValue && osdRoot.value > 100 ? Theme.warning : Theme.foreground)
    }

    Rectangle {
        x: osdRoot.barLeft
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(40, osdRoot.width - osdRoot.barRight - x)
        height: 8
        radius: Theme.notifRadius
        color: Theme.alpha(Theme.foreground, 0.16)

        Rectangle {
            readonly property real pct: osdRoot.isMutedOsd ? 0 : (osdRoot.hasValue ? Math.max(0, Math.min(100, osdRoot.value)) : 0)
            width: Math.round(parent.width * pct / 100)
            height: parent.height
            radius: parent.radius
            color: osdRoot.urgency === 2 ? Theme.error
                 : (osdRoot.hasValue && osdRoot.value > 100 ? Theme.warning : Theme.primary)
            Behavior on width { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }
        }
    }

    Text {
        visible: osdRoot.showPct
        x: osdRoot.width - osdRoot.borderPx - osdRoot.padX - width
        anchors.verticalCenter: parent.verticalCenter
        width: osdRoot.pctWidth
        horizontalAlignment: Text.AlignRight
        text: osdRoot.isMutedOsd ? "MUTE" : (Math.round(Math.max(0, osdRoot.value)) + "%")
        font.family: osdRoot.fontFamily
        font.pixelSize: Theme.sf(12)
        font.weight: Font.DemiBold
        color: osdRoot.isMutedOsd ? Theme.outline
             : osdRoot.urgency === 2 ? Theme.error
             : (osdRoot.hasValue && osdRoot.value > 100 ? Theme.warning : Theme.alpha(Theme.foreground, 0.9))
    }
}
