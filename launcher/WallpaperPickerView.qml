import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

// Modular Wallpaper Picker Grid with clipped thumbnails,
// M3 Expressive card styling, ACTIVE pill badge, and keyboard scroll sync.
ColumnLayout {
    id: root

    property var items: []
    property int selectedIndex: 0
    property bool hoverArmed: true
    readonly property int cols: 3

    signal itemHovered(int index)
    signal itemActivated(var item, int actionIndex)
    signal itemContextRequested(int index)

    function ensureVisible(idx) {
        if (idx >= 0 && idx < grid.count) grid.positionViewAtIndex(idx, GridView.Contain);
    }

    spacing: 0

    GridView {
        id: grid
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        model: root.items
        boundsBehavior: Flickable.StopAtBounds
        cellWidth: Math.floor(width / root.cols)
        cellHeight: Math.round((cellWidth - 12) * (9.0 / 16.0)) + 32

        delegate: Item {
            id: wCell
            required property var modelData
            required property int index
            readonly property bool isSel: index === root.selectedIndex
            width: grid.cellWidth
            height: grid.cellHeight

            Rectangle {
                id: cardBg
                anchors.fill: parent
                anchors.margins: 4
                radius: wCell.isSel ? Theme.cardRadius : Theme.shapeMedium
                color: wCell.isSel ? Theme.primaryContainer : Theme.surfaceContainer
                border.width: wCell.isSel ? 2 : 1
                border.color: wCell.isSel ? Theme.primary : Theme.outline_variant
                scale: wMouse.pressed ? 0.96 : (wCell.isSel ? 1.02 : 1.0)
                transformOrigin: Item.Center
                clip: true

                Behavior on border.color { ColorAnimation { duration: Theme.motionFastEffectsDuration; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration; easing.type: Easing.OutCubic } }
                Behavior on radius { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionFastOvershoot } }
                Behavior on scale { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionFastOvershoot } }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 4
                    spacing: 4

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: Math.max(0, cardBg.radius - 3)
                        Behavior on radius { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionFastOvershoot } }
                        color: Theme.background
                        clip: true

                        Image {
                            id: thumbImg
                            anchors.fill: parent
                            source: {
                                const p = String(wCell.modelData.thumbPath || wCell.modelData.wallPath || "");
                                return p ? (p.indexOf("file://") === 0 ? p : ("file://" + p)) : "";
                            }
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: true
                            sourceSize.width: 320
                            sourceSize.height: 180
                        }

                        M3Icon {
                            visible: thumbImg.status !== Image.Ready
                            anchors.centerIn: parent
                            icon: "wallpaper"
                            color: Theme.outline
                            size: Math.max(18, Math.round(22 * Config.fontScale))
                        }

                        Rectangle {
                            visible: !!wCell.modelData.isActive
                            anchors.top: parent.top
                            anchors.right: parent.right
                            anchors.margins: 5
                            width: activeTag.implicitWidth + 12
                            height: 18
                            radius: Theme.radiusSm
                            color: Theme.primary

                            Text {
                                id: activeTag
                                anchors.centerIn: parent
                                text: "ACTIVE"
                                color: Theme.on_primary
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.max(8, Math.round(9 * Config.fontScale))
                                font.bold: true
                            }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        Layout.leftMargin: 4
                        Layout.rightMargin: 4
                        text: String(wCell.modelData.title || "")
                        elide: Text.ElideRight
                        color: wCell.isSel ? Theme.foreground : Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                        font.bold: wCell.isSel
                    }
                }

                Accessible.role: Accessible.ListItem
                Accessible.name: String(wCell.modelData.title || "Wallpaper") + (wCell.modelData.isActive ? " (Active)" : "")

                MouseArea {
                    id: wMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onEntered: if (root.hoverArmed) root.itemHovered(wCell.index)
                    onClicked: (ev) => {
                        root.itemHovered(wCell.index);
                        if (ev.button === Qt.RightButton) { root.itemContextRequested(wCell.index); return; }
                        const shift = (ev.modifiers & Qt.ShiftModifier) !== 0;
                        root.itemActivated(wCell.modelData, shift ? 1 : 0);
                    }
                    onDoubleClicked: (ev) => {
                        if (ev.button === Qt.RightButton) return;
                        root.itemHovered(wCell.index);
                        root.itemActivated(wCell.modelData, 1);
                    }
                }
            }
        }
    }
}
