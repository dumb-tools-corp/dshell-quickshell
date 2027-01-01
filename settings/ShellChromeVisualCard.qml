import QtQuick
import QtQuick.Layouts
import "../popups/panels"
import ".."

// Compact 2-way miniature desktop switcher for Shell Layout (Bar + Dock | Bar Only).
ColumnLayout {
    id: root

    property string mode: "bar_dock" // "bar_dock" | "bar_only"
    signal modeSelected(string nextMode)

    objectName: "setting-item:shell_chrome_mode"
    Layout.fillWidth: true
    spacing: 6

    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            Layout.fillWidth: true
            Layout.leftMargin: 2
            text: "SHELL LAYOUT"
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
            font.bold: true
            font.letterSpacing: 0.7
        }

        Text {
            text: root.mode === "bar_only" ? "Top status bar only" : "Top status bar + app dock"
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
        }
    }

    GridLayout {
        Layout.fillWidth: true
        columns: 2
        columnSpacing: 10
        rowSpacing: 10

        ChromeSchematicTile {
            Layout.fillWidth: true
            tileId: "bar_dock"
            title: "Bar + Dock"
            subtitle: "Top bar & application dock"
            selected: root.mode !== "bar_only"
            onPicked: root.modeSelected("bar_dock")
        }

        ChromeSchematicTile {
            Layout.fillWidth: true
            tileId: "bar_only"
            title: "Bar Only"
            subtitle: "Maximum screen canvas"
            selected: root.mode === "bar_only"
            onPicked: root.modeSelected("bar_only")
        }
    }

    component ChromeSchematicTile: Rectangle {
        id: tile

        property string tileId: "bar_dock"
        property string title: ""
        property string subtitle: ""
        property bool selected: false
        signal picked()

        readonly property string dockPos: String(Config.dockPosition || "bottom").toLowerCase()
        readonly property bool hasDock: tileId === "bar_dock"

        implicitHeight: 68
        radius: Theme.cardRadius
        color: tile.selected
            ? Theme.alpha(Theme.primary, 0.11)
            : (tileHover.hovered ? Theme.cardBgHover : Theme.cardBg)
        border.width: tile.selected ? 2 : 1
        border.color: tile.selected ? Theme.primary : Theme.stroke2

        Behavior on color { ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingDecelerate } }
        Behavior on border.color { ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingDecelerate } }

        HoverHandler { id: tileHover }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: tile.picked()
        }

        RowLayout {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 12

            // Crisp miniature monitor schematic
            Rectangle {
                Layout.preferredWidth: 78
                Layout.preferredHeight: 48
                radius: Theme.controlRadius
                color: Theme.background
                border.width: 1
                border.color: tile.selected ? Theme.primary : Theme.stroke2
                clip: true

                // Top status bar
                Rectangle {
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 7
                    color: tile.selected ? Theme.alpha(Theme.primary, 0.35) : Theme.surfaceContainerHighest

                    Row {
                        anchors.left: parent.left
                        anchors.leftMargin: 3
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        Repeater {
                            model: 3
                            Rectangle { width: 4; height: 2; color: tile.selected ? Theme.primary : Theme.outline }
                        }
                    }
                    Row {
                        anchors.right: parent.right
                        anchors.rightMargin: 3
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        Rectangle { width: 3; height: 2; color: Theme.on_surface_variant }
                        Rectangle { width: 6; height: 2; color: Theme.on_surface_variant }
                    }
                }

                // Mock tiled workspace area
                Rectangle {
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.topMargin: 11
                    anchors.bottomMargin: (tile.hasDock && tile.dockPos === "bottom") ? 13 : 5
                    anchors.leftMargin: (tile.hasDock && tile.dockPos === "left") ? 13 : 5
                    anchors.rightMargin: (tile.hasDock && tile.dockPos === "right") ? 13 : 5
                    color: Theme.alpha(Theme.surfaceContainerHigh, 0.72)
                    border.width: 1
                    border.color: Theme.alpha(Theme.outline_variant, 0.7)
                }

                // Bottom dock strip
                Rectangle {
                    visible: tile.hasDock && tile.dockPos === "bottom"
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 2
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 44
                    height: 8
                    color: tile.selected ? Theme.primary : Theme.surfaceContainerHighest
                    Row {
                        anchors.centerIn: parent
                        spacing: 3
                        Repeater {
                            model: 4
                            Rectangle { width: 5; height: 5; color: tile.selected ? Theme.on_primary : Theme.on_surface_variant }
                        }
                    }
                }

                // Left / Right dock strip
                Rectangle {
                    visible: tile.hasDock && (tile.dockPos === "left" || tile.dockPos === "right")
                    anchors.top: parent.top
                    anchors.topMargin: 11
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 4
                    anchors.left: tile.dockPos === "left" ? parent.left : undefined
                    anchors.right: tile.dockPos === "right" ? parent.right : undefined
                    anchors.leftMargin: 2
                    anchors.rightMargin: 2
                    width: 8
                    color: tile.selected ? Theme.primary : Theme.surfaceContainerHighest
                    Column {
                        anchors.centerIn: parent
                        spacing: 2
                        Repeater {
                            model: 4
                            Rectangle { width: 4; height: 4; color: tile.selected ? Theme.on_primary : Theme.on_surface_variant }
                        }
                    }
                }
            }

            // Label & subtitle
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    Layout.fillWidth: true
                    text: tile.title
                    color: tile.selected ? Theme.primary : Theme.fg1
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                    font.bold: true
                    elide: Text.ElideRight
                }

                Text {
                    Layout.fillWidth: true
                    text: tile.subtitle
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                    elide: Text.ElideRight
                }
            }

            BaseIcon {
                visible: tile.selected
                icon: "check"
                size: Theme.sf(15)
                color: Theme.primary
            }
        }
    }
}
