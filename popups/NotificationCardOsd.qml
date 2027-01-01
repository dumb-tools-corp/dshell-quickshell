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
    readonly property bool isOverAmp: osdRoot.hasValue && !osdRoot.isMutedOsd && osdRoot.value > 100
    readonly property real maxScale: osdRoot.isOverAmp ? Math.max(150, osdRoot.value) : 100
    readonly property int padX: 14
    readonly property int iconSize: 24
    readonly property int pctWidth: showPct ? Math.max(38, Math.ceil(pctText.implicitWidth)) : 0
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
        cache: true
        smooth: true
    }

    BaseIcon {
        visible: osdRoot.glyph.length > 0 && osdRoot.icon.length === 0
        x: osdRoot.accentPx + osdRoot.padX
        anchors.verticalCenter: parent.verticalCenter
        width: osdRoot.iconSize
        height: osdRoot.iconSize
        icon: osdRoot.glyph
        size: Theme.sf(18)
        color: osdRoot.isMutedOsd ? Theme.fg3
             : osdRoot.urgency === 2 ? Theme.error
             : (osdRoot.isOverAmp ? Theme.warning : Theme.fg1)
    }

    BaseProgressBar {
        x: osdRoot.barLeft
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(40, osdRoot.width - osdRoot.barRight - x)
        trackHeight: 8
        value: osdRoot.isMutedOsd ? 0 : (osdRoot.hasValue ? Math.max(0, Math.min(1, osdRoot.value / osdRoot.maxScale)) : 0)
        markerRatio: osdRoot.isOverAmp ? (100.0 / osdRoot.maxScale) : -1.0
        accentColor: osdRoot.urgency === 2 ? Theme.error
                   : (osdRoot.isOverAmp ? Theme.warning : Theme.compoundBrandBg)
    }

    Text {
        id: pctText
        visible: osdRoot.showPct
        x: osdRoot.width - osdRoot.borderPx - osdRoot.padX - width
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(38, Math.ceil(implicitWidth))
        horizontalAlignment: Text.AlignRight
        text: osdRoot.isMutedOsd ? "MUTE" : (Math.round(Math.max(0, osdRoot.value)) + "%")
        font.family: Theme.monoFontFamily
        font.pixelSize: Theme.sf(12)
        font.weight: Font.DemiBold
        color: osdRoot.isMutedOsd ? Theme.fg3
             : osdRoot.urgency === 2 ? Theme.error
             : (osdRoot.isOverAmp ? Theme.warning : Theme.fg1)
    }
}
