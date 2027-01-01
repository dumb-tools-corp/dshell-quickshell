import QtQuick
import QtQuick.Layouts
import ".."
import "LauncherHelpers.js" as Helpers

// Reusable Base UI list row delegate for Launcher results (apps, commands, dsearch files,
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
    readonly property bool rowHovered: row.hoverArmed && rowPress.containsMouse

    height: (showSectionHeader ? 24 : 0) + 52
    Accessible.role: Accessible.ListItem
    Accessible.name: String(row.modelData.title || "") + (row.modelData.subtitle ? (", " + row.modelData.subtitle) : "")

    Text {
        visible: row.showSectionHeader
        x: Theme.spaceS
        y: 6
        text: row.modelData.section || ""
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeCaption2
        font.weight: Font.DemiBold
        font.letterSpacing: 0.5
        color: Theme.fg3
    }

    Rectangle {
        id: rowBg
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 52
        radius: Theme.launcherControlRadius
        color: {
            if (rowPress.pressed) return Theme.subtleBgPressed;
            if (row.cur) return Theme.subtleBgSelected;
            if (row.rowHovered) return Theme.subtleBgHover;
            return Theme.subtleBg;
        }
        border.width: row.cur ? Theme.strokeThin : 0
        border.color: row.cur ? Theme.stroke2 : "transparent"

        Behavior on border.color { ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingEasyEase } }

        // 3px left vertical brand selection indicator pill (Base UI list selection accent)
        Rectangle {
            visible: row.cur
            anchors.left: parent.left
            anchors.leftMargin: Theme.spaceXXS
            anchors.verticalCenter: parent.verticalCenter
            width: Theme.strokeThicker
            height: 22
            radius: Theme.radiusCircular
            color: Theme.compoundBrandBg
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Theme.spaceM
            anchors.rightMargin: Theme.spaceM
            spacing: Theme.spaceM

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
                    radius: Theme.launcherControlRadius
                    color: parent.swatchHex !== "" ? parent.swatchHex : "transparent"
                    border.width: Theme.strokeThin
                    border.color: row.cur ? Theme.compoundBrandStroke : Theme.stroke1
                }

                Rectangle {
                    anchors.fill: parent
                    visible: parent.swatchHex === "" && !parent.showImage
                    radius: Theme.launcherControlRadius
                    color: row.cur ? Theme.brandBg2 : Theme.bg2
                    border.width: Theme.strokeThin
                    border.color: row.cur ? Theme.alpha(Theme.compoundBrandStroke, 0.45) : Theme.stroke2
                    Behavior on color { ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingEasyEase } }
                    Behavior on border.color { ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingEasyEase } }
                    BaseIcon {
                        anchors.centerIn: parent
                        icon: row.modelData.glyph && row.modelData.glyph !== "" ? row.modelData.glyph : "file-text"
                        size: Theme.sf(16)
                        filled: row.cur
                        color: row.cur ? Theme.compoundBrandFg : Theme.fg2
                        Behavior on color { ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingEasyEase } }
                    }
                }
                AppIcon {
                    id: iconImg
                    anchors.fill: parent
                    size: 30
                    visible: parent.swatchHex === "" && parent.showImage
                    source: parent.resolvedIcon
                    onStatusChanged: if (status === Image.Error && source !== "") Helpers.markBrokenIcon(source)
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 18
                    readonly property bool hasHits: !!(row.modelData.hits && row.modelData.hits.length > 0)
                    textFormat: hasHits ? Text.StyledText : Text.PlainText
                    text: hasHits
                        ? row.highlightFn(row.modelData.title || "", row.modelData.hits, String(Theme.compoundBrandFg))
                        : String(row.modelData.title || "")
                    wrapMode: Text.NoWrap
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    color: Theme.fg1
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeBody1
                    font.weight: row.cur ? Font.DemiBold : Font.Normal
                }
                Text {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 16
                    visible: text !== ""
                    text: row.modelData.subtitle || ""
                    wrapMode: Text.NoWrap
                    maximumLineCount: 1
                    elide: Text.ElideMiddle
                    color: Theme.fg3
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeCaption1
                }
            }

            BaseIcon {
                visible: !!row.modelData.pinned
                icon: "pin"
                color: Theme.compoundBrandFg
                size: Theme.sf(12)
            }

            BaseBadge {
                visible: !!row.modelData.badge && row.modelData.badge !== "" && !row.cur
                readonly property string badgeText: String(row.modelData.badge || "")
                readonly property bool accentBadge: badgeText === "Phrase" || badgeText === "RAG" || badgeText.indexOf("Match") === 0 || badgeText.indexOf("Vision") === 0
                text: badgeText
                compact: true
                appearance: accentBadge ? "tint" : "subtle"
                tone: accentBadge ? "brand" : "neutral"
            }

            Rectangle {
                visible: row.cur
                Layout.preferredWidth: 22
                Layout.preferredHeight: 20
                radius: Theme.launcherControlRadius
                color: Theme.bg2
                border.width: Theme.strokeThin
                border.color: Theme.stroke1
                BaseIcon {
                    anchors.centerIn: parent
                    icon: "corner-down-left"
                    size: Theme.sf(11)
                    color: Theme.fg2
                }
            }
        }

        MouseArea {
            id: rowPress
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onEntered: if (row.hoverArmed) row.hovered(row.index)
            onPositionChanged: if (row.hoverArmed) row.hovered(row.index)
            onClicked: (m) => {
                row.hovered(row.index);
                if (m.button === Qt.RightButton) row.contextRequested(row.index);
                else row.activated(row.modelData);
            }
        }
    }
}
