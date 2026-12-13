import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import ".."

// Live Workspace Hover Preview Popup extracted from Workspaces.qml.
LazyLoader {
    id: loader

    required property var wsRoot
    active: wsRoot.previewWindowLoaded

    PanelWindow {
        id: previewWin
        screen: loader.wsRoot.parentBar ? loader.wsRoot.parentBar.screen : null
        readonly property bool isSidebar: Config.barStyle === "sidebar"
        readonly property bool isRightSidebar: isSidebar && Config.sidebarPosition === "right"
        readonly property bool isBottomBar: !isSidebar && Config.barPosition === "bottom"

        anchors {
            top: isSidebar ? true : !isBottomBar
            bottom: isSidebar ? false : isBottomBar
            left: isSidebar ? !isRightSidebar : true
            right: isSidebar ? isRightSidebar : false
        }
        margins.top: {
            if (isSidebar) {
                const p = loader.wsRoot.previewAnchor ? loader.wsRoot.previewAnchor.mapToItem(null, 0, 0) : Qt.point(0, 0);
                return Math.max(8, Math.round(p.y));
            }
            return isBottomBar ? 0 : ((loader.wsRoot.parentBar ? (loader.wsRoot.parentBar.margins.top + loader.wsRoot.parentBar.height) : (Theme.barMargin + Theme.barHeight)) + Theme.popupGapTop);
        }
        margins.bottom: (isSidebar || !isBottomBar) ? 0 : ((loader.wsRoot.parentBar ? (loader.wsRoot.parentBar.margins.bottom + loader.wsRoot.parentBar.height) : (Theme.barMargin + Theme.barHeight)) + Theme.popupGapBottom)
        margins.left: {
            if (isSidebar) return isRightSidebar ? 0 : (Theme.sidebarWidth + Theme.popupGapLeft);
            if (!loader.wsRoot.previewAnchor || !loader.wsRoot.parentBar) return Theme.popupGapLeft;
            const p = loader.wsRoot.previewAnchor.mapToItem(null, 0, 0);
            const screenW = loader.wsRoot.parentBar.width + loader.wsRoot.parentBar.margins.left + loader.wsRoot.parentBar.margins.right;
            const desired = p.x + loader.wsRoot.parentBar.margins.left + loader.wsRoot.previewAnchor.width / 2 - implicitWidth / 2;
            const maxX = Math.max(Theme.popupGapLeft, screenW - implicitWidth - Theme.popupGapRight);
            return Math.round(Math.max(Theme.popupGapLeft, Math.min(maxX, desired)));
        }
        margins.right: (isSidebar && isRightSidebar) ? (Theme.sidebarWidth + Theme.popupGapRight) : 0

        readonly property int maxPreviewW: screen ? Math.max(220, screen.width - Theme.popupGapLeft - Theme.popupGapRight) : 800
        readonly property int countShown: Math.min(4, loader.wsRoot.previewClients.length)
        readonly property int cardW: countShown > 0
            ? Math.min(176, Math.max(100, Math.floor((maxPreviewW - 20 - Math.max(0, countShown - 1) * 8) / countShown)))
            : 176
        readonly property int cardH: Math.min(112, screen ? Math.max(72, screen.height - Theme.barHeight - 96) : 112)
        implicitWidth: Math.min(maxPreviewW, Math.max(196, countShown * cardW + Math.max(0, countShown - 1) * 8 + 20))
        implicitHeight: cardH + 44
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-ws-preview"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        mask: Region { item: loader.wsRoot.previewOpen ? previewSurface : null }

        Rectangle {
            id: previewSurface
            visible: loader.wsRoot.previewOpen
            anchors.fill: parent
            radius: Theme.popupRadius
            color: Theme.alpha(Theme.isExpressive ? Theme.surfaceContainer : Theme.surface, 0.96)
            border.width: Theme.popupBorderWidth
            border.color: Theme.popupBorderColor

            HoverHandler {
                onHoveredChanged: {
                    loader.wsRoot.previewPopupHovered = hovered;
                    if (hovered) loader.wsRoot.cancelHidePreview();
                    else loader.wsRoot.scheduleHidePreview();
                }
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 10
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Text {
                        text: "WORKSPACE " + (loader.wsRoot.romanNumerals[loader.wsRoot.previewWsId - 1] || loader.wsRoot.previewWsId)
                        color: Theme.primary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        font.bold: true
                        font.letterSpacing: 0.7
                    }
                    Text {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        horizontalAlignment: Text.AlignRight
                        elide: Text.ElideRight
                        text: loader.wsRoot.previewClients.length + " window" + (loader.wsRoot.previewClients.length === 1 ? "" : "s")
                              + (previewWin.countShown >= 2 ? " · Right-click to move" : "")
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(9)
                    }
                    Rectangle {
                        visible: loader.wsRoot.previewClients.length > 4
                        Layout.preferredWidth: moreBadgeTxt.implicitWidth + 10
                        Layout.preferredHeight: 16
                        radius: Theme.controlRadius
                        color: Theme.primaryContainer
                        Text {
                            id: moreBadgeTxt
                            anchors.centerIn: parent
                            text: "+" + (loader.wsRoot.previewClients.length - 4) + " more"
                            color: Theme.onPrimaryContainer
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(9)
                            font.bold: true
                        }
                    }
                }

                Row {
                    spacing: 8
                    Repeater {
                        model: loader.wsRoot.previewOpen ? loader.wsRoot.previewClients.slice(0, 4) : []
                        delegate: Rectangle {
                            id: pvCard
                            required property var modelData
                            readonly property var wlHandle: loader.wsRoot.findWaylandToplevel(modelData.address)
                            width: previewWin.cardW
                            height: previewWin.cardH
                            radius: Theme.cardRadius
                            clip: true
                            color: Theme.surfaceContainerHigh
                            border.width: pvMouse.containsMouse ? 1.5 : 1
                            border.color: pvMouse.containsMouse ? Theme.primary : Theme.outline_variant

                            ScreencopyView {
                                id: pvThumb
                                anchors.fill: parent
                                anchors.bottomMargin: 20
                                captureSource: pvCard.wlHandle
                                live: true
                                paintCursor: false
                                constraintSize: Qt.size(previewWin.cardW, previewWin.cardH - 20)
                            }

                            Text {
                                visible: !pvThumb.hasContent
                                anchors.centerIn: parent
                                anchors.verticalCenterOffset: -10
                                text: (pvCard.modelData.className || "W").charAt(0).toUpperCase()
                                color: Theme.primary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(18)
                                font.bold: true
                            }

                            Rectangle {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                height: 20
                                color: Theme.alpha(Theme.surface, 0.94)
                                Text {
                                    anchors.fill: parent
                                    anchors.leftMargin: 6
                                    anchors.rightMargin: 6
                                    verticalAlignment: Text.AlignVCenter
                                    elide: Text.ElideRight
                                    text: pvCard.modelData.title
                                    color: Theme.foreground
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(9)
                                }
                            }

                            MouseArea {
                                id: pvMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: (mouse) => {
                                    if (mouse.button === Qt.MiddleButton) {
                                        Quickshell.execDetached(["hyprctl", "dispatch", "closewindow", "address:" + pvCard.modelData.address]);
                                        loader.wsRoot.previewClients = loader.wsRoot.previewClients.filter(c => c.address !== pvCard.modelData.address);
                                    } else {
                                        loader.wsRoot.previewWsId = -1;
                                        Quickshell.execDetached(["hyprctl", "dispatch", "focuswindow", "address:" + pvCard.modelData.address]);
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
