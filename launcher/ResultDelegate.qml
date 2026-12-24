import QtQuick
import QtQuick.Layouts
import ".."
import "LauncherHelpers.js" as Helpers

// Reusable list row delegate for Launcher results (apps, commands, dsearch files,
// OCR/PDF hits, web captures, calendar events, clipboard, dmenu).
Item {
    id: row

    required property var modelData
    required property int index
    required property int selectedIndex
    required property bool showSectionHeader
    required property var highlightFn
    required property var iconSrcFn
    property bool hoverArmed: true

    signal hovered(int rowIndex)
    signal activated(var item)
    signal contextRequested(int rowIndex)

    readonly property bool cur: index === selectedIndex

    height: (showSectionHeader ? 24 : 0) + 52
    Accessible.role: Accessible.ListItem
    Accessible.name: String(row.modelData.title || "") + (row.modelData.subtitle ? (", " + row.modelData.subtitle) : "")

    Text {
        visible: row.showSectionHeader
        x: 8
        y: 6
        text: row.modelData.section || ""
        font.family: Theme.fontFamily
        font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
        font.bold: true
        font.letterSpacing: 0.5
        color: Theme.on_surface_variant
    }

    Rectangle {
        id: rowBg
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 52
        radius: row.cur ? Theme.shapeMedium : Theme.controlRadius
        color: row.cur ? Theme.primaryContainer : ((row.hoverArmed && rowHover.hovered) ? Theme.alpha(Theme.foreground, 0.05) : "transparent")
        border.width: row.cur ? 1 : 0
        border.color: Theme.alpha(Theme.primary, 0.45)
        scale: rowPress.pressed ? 0.988 : 1.0
        transformOrigin: Item.Center
        Behavior on radius { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionFastOvershoot } }
        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration; easing.type: Easing.OutCubic } }
        Behavior on border.color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
        Behavior on scale { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionFastOvershoot * 0.4 } }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 12
            spacing: 12

            Item {
                Layout.preferredWidth: 30
                Layout.preferredHeight: 30

                readonly property string swatchHex: row.modelData.swatchColor ? String(row.modelData.swatchColor) : ""
                readonly property string _rawIcon: (!swatchHex && row.modelData.icon)
                    ? row.iconSrcFn(row.modelData.icon, row.modelData.iconFb)
                    : ""
                readonly property string resolvedIcon: (_rawIcon !== "" && !Helpers.isBrokenIcon(_rawIcon)) ? _rawIcon : ""
                readonly property bool showImage: resolvedIcon !== "" && iconImg.status !== Image.Error

                // Inline color swatch preview for Clipboard #HEX / rgb() entries
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 2
                    visible: parent.swatchHex !== ""
                    radius: Theme.shapeSmall
                    color: parent.swatchHex !== "" ? parent.swatchHex : "transparent"
                    border.width: 1
                    border.color: row.cur ? Theme.primary : Theme.outline
                }

                Rectangle {
                    anchors.fill: parent
                    visible: parent.swatchHex === "" && !parent.showImage
                    radius: row.cur ? Theme.shapeMedium : Theme.shapeSmall
                    color: row.cur ? Theme.alpha(Theme.primary, 0.20) : Theme.surface_variant
                    border.width: 1
                    border.color: row.cur ? Theme.alpha(Theme.primary, 0.45) : Theme.outline_variant
                    Behavior on radius { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionFastOvershoot } }
                    Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration; easing.type: Easing.OutCubic } }
                    Behavior on border.color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
                    M3Icon {
                        anchors.centerIn: parent
                        icon: row.modelData.glyph && row.modelData.glyph !== "" ? row.modelData.glyph : "description"
                        size: Math.max(14, Math.round(16 * Config.fontScale))
                        color: row.cur ? Theme.primary : Theme.on_surface_variant
                        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
                    }
                }
                Image {
                    id: iconImg
                    anchors.fill: parent
                    visible: parent.swatchHex === "" && parent.showImage
                    source: parent.resolvedIcon
                    sourceSize.width: 32
                    sourceSize.height: 32
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    cache: true
                    smooth: true
                    onStatusChanged: if (status === Image.Error && source.toString() !== "") Helpers.markBrokenIcon(source.toString())
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 18
                    textFormat: Text.StyledText
                    text: row.highlightFn(row.modelData.title || "", row.modelData.hits || [], String(Theme.primary))
                    wrapMode: Text.NoWrap
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    color: Theme.on_surface
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                }
                Text {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 16
                    visible: text !== ""
                    text: row.modelData.subtitle || ""
                    wrapMode: Text.NoWrap
                    maximumLineCount: 1
                    elide: Text.ElideMiddle
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }
            }

            Text {
                visible: !!row.modelData.pinned
                text: Theme.icon("󰐃")
                color: Theme.primary
                font.family: Theme.iconFontFor("󰐃")
                font.pixelSize: Theme.fontSizeSmall
            }

            Text {
                visible: !!row.modelData.badge && row.modelData.badge !== "" && !row.cur
                text: row.modelData.badge || ""
                color: {
                    const b = String(row.modelData.badge || "");
                    return (b === "Phrase" || b === "RAG" || b.indexOf("Match") === 0 || b.indexOf("Vision") === 0)
                        ? Theme.primary : Theme.on_surface_variant;
                }
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
            }

            Rectangle {
                visible: row.cur
                Layout.preferredWidth: 22
                Layout.preferredHeight: 20
                radius: Theme.shapeExtraSmall
                color: Theme.alpha(Theme.foreground, 0.10)
                border.width: 1
                border.color: Theme.outline_variant
                Text {
                    anchors.centerIn: parent
                    text: "↵"
                    font.pixelSize: Math.max(10, Math.round(12 * Config.fontScale))
                    color: Theme.on_surface_variant
                }
            }
        }

        MouseArea {
            id: rowPress
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onEntered: if (row.hoverArmed) row.hovered(row.index)
            onPositionChanged: if (row.hoverArmed) row.hovered(row.index)
            onClicked: (m) => {
                row.hovered(row.index);
                if (m.button === Qt.RightButton) row.contextRequested(row.index);
                else row.activated(row.modelData);
            }
        }
        HoverHandler { id: rowHover }
    }
}
