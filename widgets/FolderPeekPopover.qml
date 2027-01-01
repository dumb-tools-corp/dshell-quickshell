import QtQuick
import QtQuick.Layouts
import "DesktopEntityModel.js" as EntityModel
import ".."

// Inline Quick-Peek Popover showing recent entries inside a desktop FolderWidget.
Rectangle {
    id: peekPop

    required property var folder

    visible: folder.peekOpen
    z: 55
    width: 276
    height: peekCol.implicitHeight + 20
    readonly property var _clampedPos: EntityModel.clampMenuRelativeToAnchor(
        folder.x, folder.y, folder.width, width, height,
        folder.boundsWidth, folder.boundsHeight,
        { top: ShellGeometry.desktopSafeTop, bottom: ShellGeometry.desktopSafeBottom, left: ShellGeometry.desktopSafeLeft, right: ShellGeometry.desktopSafeRight },
        8)
    x: _clampedPos.x
    y: _clampedPos.y
    radius: Theme.popupRadius
    color: Theme.surface
    border.width: Theme.popupBorderWidth
    border.color: Theme.popupBorderColor

    MouseArea { anchors.fill: parent }

    ColumnLayout {
        id: peekCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 10
        spacing: 8

        // Header: folder icon + label + item count + close
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                text: peekPop.folder.resolvedFolderIcon
                color: peekPop.folder.accentColor
                font.family: peekPop.folder.folderIconUsesLucideFont ? Theme.iconFontFor(peekPop.folder.folderIcon) : Theme.fontFamily
                font.pixelSize: Theme.sf(14)
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                Text {
                    Layout.fillWidth: true
                    text: peekPop.folder.folderLabel
                    elide: Text.ElideRight
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                }
                Text {
                    Layout.fillWidth: true
                    text: peekPop.folder.peekLoading ? "Scanning…"
                        : (peekPop.folder.peekTotalCount === 0 ? "Empty folder" : (peekPop.folder.peekTotalCount + " item" + (peekPop.folder.peekTotalCount === 1 ? "" : "s") + " · recent"))
                    color: Theme.outline
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(9)
                }
            }
            Rectangle {
                width: 22; height: 22; radius: Theme.windowRounding
                color: peekRefM.containsMouse ? Theme.surface_variant : "transparent"
                BaseIcon { anchors.centerIn: parent; icon: "refresh-cw"; size: Theme.sf(12); color: Theme.on_surface_variant }
                MouseArea { id: peekRefM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: peekPop.folder.refreshQuickPeek() }
            }
            Rectangle {
                width: 22; height: 22; radius: Theme.windowRounding
                color: peekCloseM.containsMouse ? Theme.surface_variant : "transparent"
                BaseIcon { anchors.centerIn: parent; icon: "x"; size: Theme.fontSizeSmall; color: Theme.on_surface_variant }
                MouseArea { id: peekCloseM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: peekPop.folder.peekOpen = false }
            }
        }

        Rectangle { Layout.fillWidth: true; height: 1; color: Theme.outline_variant }

        // Empty state
        Text {
            visible: !peekPop.folder.peekLoading && peekPop.folder.peekEntries.length === 0
            Layout.fillWidth: true
            Layout.topMargin: 8
            Layout.bottomMargin: 8
            horizontalAlignment: Text.AlignHCenter
            text: "No visible files in this folder"
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
        }

        // Recent entries list (up to 8)
        ColumnLayout {
            visible: peekPop.folder.peekEntries.length > 0
            Layout.fillWidth: true
            spacing: 3

            Repeater {
                model: peekPop.folder.peekEntries
                delegate: Rectangle {
                    id: pRow
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredHeight: 30
                    radius: Theme.windowRounding
                    color: pRowM.containsMouse ? Theme.alpha(peekPop.folder.accentColor, 0.14) : "transparent"

                    MouseArea {
                        id: pRowM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: peekPop.folder.openPeekEntry(pRow.modelData)
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 6
                        anchors.rightMargin: 4
                        spacing: 7

                        BaseIcon {
                            icon: peekPop.folder.peekGlyph(pRow.modelData)
                            size: Theme.fontSize
                            color: pRow.modelData.isDir ? peekPop.folder.accentColor : Theme.on_surface_variant
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            Text {
                                Layout.fillWidth: true
                                text: pRow.modelData.name
                                elide: Text.ElideMiddle
                                color: Theme.foreground
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(10)
                                font.bold: pRow.modelData.isDir
                            }
                            Text {
                                Layout.fillWidth: true
                                text: pRow.modelData.meta
                                elide: Text.ElideRight
                                color: Theme.outline
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(8)
                            }
                        }

                        // 1-click Copy Path button
                        Rectangle {
                            width: 22
                            height: 22
                            radius: Theme.windowRounding
                            color: cpPathM.containsMouse ? Theme.surface_variant : "transparent"
                            BaseIcon {
                                anchors.centerIn: parent
                                icon: "copy"
                                size: Theme.fontSizeSmall
                                color: cpPathM.containsMouse ? Theme.primary : Theme.outline
                            }
                            MouseArea {
                                id: cpPathM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: peekPop.folder.copyPeekPath(pRow.modelData)
                            }
                        }
                    }
                }
            }
        }

        Rectangle { Layout.fillWidth: true; height: 1; color: Theme.outline_variant }

        // Footer: Open in Files | Copy Folder Path
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: Theme.controlHeightXs
                radius: Theme.windowRounding
                color: peekOpenM.containsMouse ? Theme.alpha(peekPop.folder.accentColor, 0.22) : Theme.surface_variant
                Row {
                    anchors.centerIn: parent
                    spacing: Theme.spaceXS
                    BaseIcon { anchors.verticalCenter: parent.verticalCenter; icon: "folder-open"; size: Theme.sf(11); color: Theme.foreground }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Open in Files"
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeCaption2
                        font.weight: Font.DemiBold
                    }
                }
                MouseArea {
                    id: peekOpenM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { peekPop.folder.peekOpen = false; peekPop.folder.openInFileManager(); }
                }
            }

            Rectangle {
                Layout.preferredWidth: 74
                Layout.preferredHeight: Theme.controlHeightXs
                radius: Theme.windowRounding
                color: peekCopyM.containsMouse ? Theme.surface_variant : "transparent"
                border.width: 1
                border.color: Theme.outline_variant
                Row {
                    anchors.centerIn: parent
                    spacing: Theme.spaceXS
                    BaseIcon { anchors.verticalCenter: parent.verticalCenter; icon: "copy"; size: Theme.sf(11); color: Theme.on_surface_variant }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Path"
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeCaption2
                    }
                }
                MouseArea {
                    id: peekCopyM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: peekPop.folder.copyPeekPath({ path: Config.expandHome(peekPop.folder.rootPath), name: peekPop.folder.folderLabel })
                }
            }
        }
    }
}
