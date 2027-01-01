import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import ".."

// Modular Wallpaper Picker Grid with clipped thumbnails,
// Base UI card styling, ACTIVE badge, and keyboard scroll sync.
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
        ScrollBar.vertical: BaseScrollBar {}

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
                radius: Theme.launcherCardRadius
                color: {
                    if (wMouse.pressed) return Theme.cardBgPressed;
                    if (wCell.isSel) return Theme.cardBgSelected;
                    if (wMouse.containsMouse) return Theme.cardBgHover;
                    return Theme.cardBg;
                }
                border.width: wCell.isSel ? Theme.strokeThick : Theme.strokeThin
                border.color: wCell.isSel ? Theme.compoundBrandStroke : Theme.stroke2
                scale: wMouse.pressed ? 0.98 : 1.0
                transformOrigin: Item.Center
                clip: true

                Behavior on border.color { ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingEasyEase } }
                Behavior on color { ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingEasyEase } }
                Behavior on scale { NumberAnimation { duration: Theme.durationFaster; easing.type: Theme.easingDecelerate } }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 4
                    spacing: 4

                    Rectangle {
                        id: thumbBox
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: Theme.launcherRadius
                        color: Theme.bg3
                        clip: true

                        BaseImage {
                            id: thumbImg
                            anchors.fill: parent
                            radius: Theme.launcherRadius
                            maskColor: Theme.bg3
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

                        BaseIcon {
                            visible: thumbImg.status !== Image.Ready
                            anchors.centerIn: parent
                            icon: "wallpaper"
                            color: Theme.fg3
                            size: Theme.sf(22)
                        }

                        BaseBadge {
                            visible: !!wCell.modelData.isActive
                            anchors.top: parent.top
                            anchors.right: parent.right
                            anchors.margins: 6
                            text: "ACTIVE"
                            appearance: "filled"
                            tone: "brand"
                            compact: true
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        Layout.leftMargin: 4
                        Layout.rightMargin: 4
                        text: String(wCell.modelData.title || "")
                        elide: Text.ElideRight
                        color: wCell.isSel ? Theme.fg1 : Theme.fg3
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeCaption2
                        font.weight: wCell.isSel ? Font.DemiBold : Font.Normal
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
