import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import ".."
import "WindowSwitcherHelpers.js" as Helpers

// Single live ScreencopyView thumbnail tile in WindowSwitcher.
Rectangle {
    id: tile

    property var winData: null
    property int itemIndex: 0
    property bool selected: false
    property var wlHandle: null
    property bool liveOpen: false
    property bool hoverArmed: false

    signal hovered(int idx, bool armHover)
    signal activated(int idx)
    signal closeRequested(string address)

    readonly property string appName: Helpers.shortAppName(winData)
    readonly property string iconSource: winData ? String(winData.icon || "") : ""
    readonly property string wsBadge: winData ? Helpers.romanWs(winData.wsId, winData.wsName) : ""
    readonly property string monBadge: winData ? String(winData.monitorName || "") : ""
    readonly property bool isMinimized: !!(winData && winData.minimized)

    radius: Theme.cardRadius
    clip: true
    color: selected ? Theme.surfaceContainerHighest
                    : (tileM.containsMouse ? Theme.surfaceContainerHigh : Theme.surfaceContainer)
    border.width: selected ? 2 : 1
    border.color: selected ? Theme.primary : (tileM.containsMouse ? Theme.alpha(Theme.foreground, 0.28) : Theme.alpha(Theme.outline_variant, 0.7))
    Accessible.role: Accessible.ListItem
    Accessible.name: String((winData && winData.title) || appName)

    Behavior on border.color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
    Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

    // Live Wayland window thumbnail
    Item {
        anchors.fill: parent
        anchors.margins: 2
        anchors.bottomMargin: 24

        ScreencopyView {
            id: swThumb
            anchors.fill: parent
            captureSource: tile.wlHandle
            live: tile.liveOpen && tile.wlHandle !== null
            paintCursor: false
            constraintSize: Qt.size(Math.max(80, tile.width - 4), Math.max(60, tile.height - 26))
        }
    }

    // Fallback icon while frame loads or when unavailable
    Item {
        visible: !swThumb.hasContent
        anchors.fill: parent
        anchors.bottomMargin: 24

        AppIcon {
            id: appIc
            visible: ready && tile.iconSource.length > 0
            anchors.centerIn: parent
            width: 34
            height: 34
            size: 34
            source: tile.iconSource
        }

        Text {
            visible: !appIc.visible
            anchors.centerIn: parent
            text: tile.appName.charAt(0).toUpperCase()
            color: tile.selected ? Theme.primary : Theme.foreground
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(20)
            font.bold: true
        }
    }

    // Bottom strip with crisp hairline divider, app icon, short name & workspace pill
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 26
        color: tile.selected ? Theme.alpha(Theme.primary, 0.16) : Theme.alpha(Theme.surface, 0.96)

        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 1
            color: tile.selected ? Theme.alpha(Theme.primary, 0.45) : Theme.alpha(Theme.outline_variant, 0.7)
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 6
            anchors.rightMargin: 5
            spacing: 5

            AppIcon {
                visible: ready && tile.iconSource.length > 0
                Layout.preferredWidth: 13
                Layout.preferredHeight: 13
                size: 13
                source: tile.iconSource
                plateBorderColor: "transparent"
            }

            Text {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: tile.appName
                color: tile.selected ? Theme.foreground : Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                font.bold: tile.selected
            }

            Rectangle {
                visible: Quickshell.screens.length > 1 && tile.monBadge.length > 0
                Layout.preferredWidth: Math.max(18, monLbl.implicitWidth + 8)
                Layout.preferredHeight: 14
                radius: Theme.windowRounding
                color: Theme.alpha(Theme.surface_variant, 0.95)
                border.width: 1
                border.color: Theme.alpha(Theme.outline_variant, 0.7)
                Text {
                    id: monLbl
                    anchors.centerIn: parent
                    text: tile.monBadge
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(8)
                    font.bold: true
                }
            }

            Rectangle {
                visible: tile.wsBadge.length > 0
                Layout.preferredWidth: Math.max(16, wsLbl.implicitWidth + 8)
                Layout.preferredHeight: 14
                radius: Theme.windowRounding
                color: tile.isMinimized
                    ? Theme.warning
                    : (tile.selected ? Theme.primary : Theme.alpha(Theme.surface_variant, 0.95))
                Text {
                    id: wsLbl
                    anchors.centerIn: parent
                    text: tile.wsBadge
                    color: tile.isMinimized
                        ? Theme.on_warning
                        : (tile.selected ? Theme.on_primary : Theme.on_surface_variant)
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.max(8, Math.round(8 * Config.fontScale))
                    font.bold: true
                }
            }
        }
    }

    MouseArea {
        id: tileM
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        onPositionChanged: tile.hovered(tile.itemIndex, true)
        onEntered: if (tile.hoverArmed) tile.hovered(tile.itemIndex, false)
        onClicked: (mouse) => {
            if (mouse.button === Qt.MiddleButton) {
                tile.closeRequested(tile.winData ? String(tile.winData.address || "") : "");
            } else {
                tile.activated(tile.itemIndex);
            }
        }
    }

    // Top-right hover close (×) button
    Rectangle {
        visible: tileM.containsMouse || closeTileM.containsMouse || tile.selected
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: 5
        anchors.rightMargin: 5
        width: 20
        height: 20
        radius: Theme.windowRounding
        color: closeTileM.containsMouse ? Theme.error : Theme.alpha(Theme.surface, 0.85)
        border.width: 1
        border.color: closeTileM.containsMouse ? Theme.error : Theme.alpha(Theme.outline_variant, 0.8)
        z: 4
        Accessible.role: Accessible.Button
        Accessible.name: "Close " + tile.appName

        Text {
            anchors.centerIn: parent
            text: Theme.icon("x")
            color: closeTileM.containsMouse ? Theme.on_error : Theme.foreground
            font.family: Theme.iconFontFor("x")
            font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
            font.bold: true
        }

        MouseArea {
            id: closeTileM
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tile.closeRequested(tile.winData ? String(tile.winData.address || "") : "")
        }
    }
}
