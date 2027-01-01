import QtQuick
import ".."

// Preview zones and top Snap Layouts bar for SnapOverlay:
// 1. Complementary split outline
// 2. Primary target snap ghost preview with center label & auto-commit dwell bar
// 3. Windows 11-style top Snap Layouts bar
Item {
    id: zones

    property string mode: "hidden"
    property bool hasComp: false
    property real cx: 0
    property real cy: 0
    property real cw: 0
    property real ch: 0

    property bool hasPreview: false
    property real px: 0
    property real py: 0
    property real pw: 0
    property real ph: 0
    property string zoneLabel: ""
    property string zoneSublabel: ""
    property string zoneIcon: "grid-2x2"
    property int autoCommitMs: 0
    property int zoneRevision: 0

    property bool showTopBar: false
    property real topBarX: 0
    property real topBarY: 8
    property int hoverLayout: -1
    property int hoverSlot: -1
    property int availWidth: 1280
    property var snapLayouts: []

    onZoneRevisionChanged: dwellFill.triggerDwell()
    onModeChanged: {
        if (zones.mode !== "preview") {
            dwellAnim.stop();
            dwellFill.width = 0;
        } else {
            dwellFill.triggerDwell();
        }
    }

    // 1. Complementary split outline (subtle visual guide showing the 2nd pane of a split)
    Rectangle {
        id: compGhost
        visible: zones.mode === "preview" && zones.hasComp
        x: zones.cx
        y: zones.cy
        width: zones.cw
        height: zones.ch
        radius: Theme.windowRounding
        color: Theme.alpha(Theme.surface, 0.22)
        border.width: 1
        border.color: Theme.alpha(Theme.outline, 0.55)

        Behavior on x { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        Behavior on y { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        Behavior on height { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

        Text {
            anchors.centerIn: parent
            text: "Open Split Pane"
            color: Theme.alpha(Theme.foreground, 0.55)
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
        }
    }

    // 2. Primary target snap ghost preview
    Rectangle {
        id: previewGhost
        visible: zones.mode === "preview" && zones.hasPreview
        x: zones.px
        y: zones.py
        width: zones.pw
        height: zones.ph
        radius: Theme.windowRounding
        color: Theme.alpha(Theme.primary, 0.17)
        border.width: 2
        border.color: Theme.primary

        Behavior on x { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        Behavior on y { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        Behavior on height { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

        // Center zone label badge
        Rectangle {
            anchors.centerIn: parent
            visible: zones.zoneLabel.length > 0
            width: Math.min(parent.width - 24, badgeCol.implicitWidth + 28)
            height: badgeCol.implicitHeight + 16
            radius: Theme.windowRounding
            color: Theme.alpha(Theme.surface, 0.92)
            border.width: 1
            border.color: Theme.primary

            Column {
                id: badgeCol
                anchors.centerIn: parent
                spacing: 2

                Row {
                    id: badgeLabelRow
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 6
                    Text {
                        text: Theme.icon(zones.zoneIcon)
                        color: Theme.primary
                        font.family: Theme.iconFontFor(zones.zoneIcon)
                        font.pixelSize: Theme.sf(14)
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: zones.zoneLabel
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(12)
                        font.bold: true
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                Text {
                    id: badgeSublabelTxt
                    visible: zones.zoneSublabel.length > 0
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: zones.zoneSublabel
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                }

                // Auto-commit dwell progress bar (fills smoothly over autoCommitMs)
                Rectangle {
                    id: dwellTrack
                    visible: zones.autoCommitMs > 0
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.max(110, badgeLabelRow.implicitWidth, badgeSublabelTxt.visible ? badgeSublabelTxt.implicitWidth : 0)
                    height: 3
                    radius: Theme.windowRounding
                    color: Theme.alpha(Theme.outline_variant, 0.45)

                    Rectangle {
                        id: dwellFill
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: 0
                        radius: Theme.windowRounding
                        color: Theme.primary

                        function triggerDwell() {
                            dwellAnim.stop();
                            dwellFill.width = 0;
                            if (zones.mode === "preview" && zones.hasPreview && zones.autoCommitMs > 0) {
                                dwellAnim.restart();
                            }
                        }

                        Component.onCompleted: Qt.callLater(triggerDwell)

                        NumberAnimation {
                            id: dwellAnim
                            target: dwellFill
                            property: "width"
                            from: 0
                            to: dwellTrack.width
                            duration: Math.max(200, zones.autoCommitMs)
                            easing.type: Easing.Linear
                        }
                    }
                }
            }
        }
    }

    // 3. Windows 11-style Top Snap Layouts Bar
    // Geometry contract: width=min(520, screen.width-40), height=68, padding=(12,10), 6 cards with 8px gap.
    Rectangle {
        id: topSnapBar
        visible: zones.mode === "preview" && zones.showTopBar
        readonly property int cardW: Math.max(40, Math.floor((width - 24 - 5 * 8) / 6))
        width: Math.min(520, Math.max(300, zones.availWidth - 40))
        x: Math.max(20, Math.min(zones.topBarX, Math.max(20, zones.availWidth - width - 20)))
        y: zones.topBarY
        height: 68
        radius: Theme.windowRounding
        color: Theme.alpha(Theme.surface, 0.95)
        border.width: 1
        border.color: Theme.outline_variant
        z: 5

        Row {
            x: 12
            y: 10
            spacing: 8

            Repeater {
                model: zones.snapLayouts
                delegate: Rectangle {
                    id: layoutCard
                    required property var modelData
                    required property int index
                    readonly property bool cardHovered: zones.hoverLayout === index
                    width: topSnapBar.cardW
                    height: 48
                    radius: Theme.windowRounding
                    color: cardHovered ? Theme.alpha(Theme.primary, 0.10) : Theme.alpha(Theme.surface_variant, 0.55)
                    border.width: 1
                    border.color: cardHovered ? Theme.primary : Theme.outline_variant

                    Repeater {
                        model: layoutCard.modelData.slots
                        delegate: Rectangle {
                            required property var modelData
                            required property int index
                            readonly property bool slotActive: zones.hoverLayout === layoutCard.index && zones.hoverSlot === index
                            readonly property real pad: 3
                            readonly property real innerW: layoutCard.width - pad * 2
                            readonly property real innerH: layoutCard.height - pad * 2
                            x: pad + Math.round(modelData.rx * innerW) + 1
                            y: pad + Math.round(modelData.ry * innerH) + 1
                            width: Math.max(6, Math.round(modelData.rw * innerW) - 2)
                            height: Math.max(6, Math.round(modelData.rh * innerH) - 2)
                            radius: Theme.windowRounding
                            color: slotActive
                                ? Theme.primary
                                : (layoutCard.cardHovered ? Theme.alpha(Theme.foreground, 0.22) : Theme.alpha(Theme.foreground, 0.14))
                            border.width: 1
                            border.color: slotActive ? Theme.primary : Theme.alpha(Theme.outline, 0.55)
                        }
                    }
                }
            }
        }
    }
}
