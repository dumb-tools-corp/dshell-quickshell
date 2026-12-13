import QtQuick
import QtQuick.Layouts
import "WidgetCatalog.js" as Catalog
import ".."

// Inline right-click Folder Customizer popover (Label, 24 Icons + Custom Glyph, 16 Colors + Custom Hex).
Rectangle {
    id: customizer

    required property var folder

    visible: folder.customizerOpen
    z: 50
    width: 248
    height: popCol.implicitHeight + 20
    x: (folder.x + folder.width + width + 16 > folder.boundsWidth) ? (-width - 8) : (folder.width + 8)
    y: Math.max(-folder.y + folder.topSafeMargin, Math.min(0, folder.boundsHeight - folder.y - height - 12))
    radius: Theme.popupRadius
    color: Theme.surface
    border.width: Theme.popupBorderWidth
    border.color: Theme.popupBorderColor

    MouseArea { anchors.fill: parent }

    ColumnLayout {
        id: popCol
        anchors.fill: parent
        anchors.margins: 10
        spacing: 8

        // Header with folder path
        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Text {
                    Layout.fillWidth: true
                    text: customizer.folder.folderLabel
                    elide: Text.ElideRight
                    color: Theme.foreground
                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
                }
                Text {
                    Layout.fillWidth: true
                    text: Config.tildePath(customizer.folder.rootPath)
                    elide: Text.ElideMiddle
                    color: Theme.outline
                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9)
                }
            }
            Rectangle {
                visible: !customizer.folder.isFile
                width: 22; height: 22; radius: Config.cornerRadius
                color: peekBtnM.containsMouse ? Theme.alpha(customizer.folder.accentColor, 0.22) : "transparent"
                border.width: 1
                border.color: peekBtnM.containsMouse ? customizer.folder.accentColor : Theme.outline_variant
                Text {
                    anchors.centerIn: parent
                    text: Theme.icon("󰈈")
                    color: peekBtnM.containsMouse ? customizer.folder.accentColor : Theme.on_surface_variant
                    font.family: Theme.iconFontFor("󰈈"); font.pixelSize: Theme.sf(12)
                }
                MouseArea {
                    id: peekBtnM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: customizer.folder.toggleQuickPeek()
                }
            }
            Text {
                text: Theme.icon("󰅖")
                color: Theme.on_surface_variant; font.family: Theme.iconFontFor("󰅖"); font.pixelSize: Theme.sf(12)
                MouseArea {
                    anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor
                    onClicked: customizer.folder.customizerOpen = false
                }
            }
        }

        // Custom display label input (renames desktop shortcut only, never disk folder)
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 26
            radius: Config.cornerRadius
            color: Theme.background
            border.width: 1
            border.color: labelIn.activeFocus ? Theme.primary : Theme.outline_variant

            TextInput {
                id: labelIn
                anchors.fill: parent
                anchors.leftMargin: 8; anchors.rightMargin: 8
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                selectByMouse: true
                text: customizer.folder.folderLabel
                color: Theme.foreground
                selectionColor: Theme.primary
                selectedTextColor: Theme.on_primary
                font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                onAccepted: customizer.folder.applyCustomLabel(text)
                onEditingFinished: customizer.folder.applyCustomLabel(text)
                Keys.onEscapePressed: customizer.folder.customizerOpen = false
            }
        }

        // 6x4 icon selector grid (24 curated icons)
        GridLayout {
            Layout.fillWidth: true
            columns: 6
            columnSpacing: 4
            rowSpacing: 4

            Repeater {
                model: Catalog.FOLDER_ICONS
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool sel: customizer.folder.folderIcon === modelData.glyph
                    Layout.fillWidth: true
                    Layout.preferredHeight: 28
                    radius: Config.cornerRadius
                    color: sel ? Theme.alpha(customizer.folder.accentColor, 0.25) : Theme.alpha(Theme.surface_variant, 0.7)
                    border.width: 1
                    border.color: sel ? customizer.folder.accentColor : Theme.outline_variant

                    Text {
                        anchors.centerIn: parent
                        text: parent.modelData.glyph
                        color: parent.sel ? customizer.folder.accentColor : Theme.foreground
                        font.family: Theme.fontFamily; font.pixelSize: Theme.sf(14)
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Config.updateDesktopFolder(customizer.folder.folderId, { icon: parent.modelData.glyph })
                    }
                }
            }
        }

        // Custom icon glyph / emoji input
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 24
                radius: Config.cornerRadius
                color: Theme.background
                border.width: 1
                border.color: glyphIn.activeFocus ? Theme.primary : Theme.outline_variant

                TextInput {
                    id: glyphIn
                    anchors.fill: parent
                    anchors.leftMargin: 7; anchors.rightMargin: 7
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    color: Theme.foreground
                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10)
                    onAccepted: {
                        if (customizer.folder.applyCustomGlyph(text)) text = "";
                    }
                    Text {
                        visible: !glyphIn.text
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Custom icon / emoji…"
                        color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10)
                    }
                }
            }

            Rectangle {
                Layout.preferredWidth: 42
                Layout.preferredHeight: 24
                radius: Config.cornerRadius
                color: setGMouse.containsMouse ? Theme.primary : Theme.surface_variant
                border.width: 1; border.color: Theme.outline_variant
                Text {
                    anchors.centerIn: parent; text: "Set"
                    color: setGMouse.containsMouse ? Theme.on_primary : Theme.foreground
                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10); font.bold: true
                }
                MouseArea {
                    id: setGMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: { if (customizer.folder.applyCustomGlyph(glyphIn.text)) glyphIn.text = ""; }
                }
            }
        }

        // 8x2 Color swatch grid (16 wallpaper-independent colors)
        GridLayout {
            Layout.fillWidth: true
            columns: 8
            columnSpacing: 5
            rowSpacing: 5

            Repeater {
                model: Catalog.FOLDER_COLORS
                delegate: Rectangle {
                    required property string modelData
                    readonly property color cVal: Catalog.resolveFolderColor(modelData)
                    readonly property bool sel: Catalog.resolveFolderColor(customizer.folder.folderColorKey).toLowerCase() === modelData.toLowerCase()
                    Layout.fillWidth: true
                    Layout.preferredHeight: 20
                    radius: Config.cornerRadius
                    color: cVal
                    border.width: sel ? 2 : 1
                    border.color: sel ? Theme.foreground : Theme.outline_variant
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            const picked = parent.modelData;
                            hexIn.text = picked;
                            Config.updateDesktopFolder(customizer.folder.folderId, { colorKey: picked });
                        }
                    }
                }
            }
        }

        // Custom #RRGGBB hex color input with live swatch preview
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                Layout.preferredWidth: 24
                Layout.preferredHeight: 24
                radius: Config.cornerRadius
                color: customizer.folder.accentColor
                border.width: 1
                border.color: Theme.outline_variant
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 24
                radius: Config.cornerRadius
                color: Theme.background
                border.width: 1
                border.color: hexIn.activeFocus ? Theme.primary : Theme.outline_variant

                TextInput {
                    id: hexIn
                    anchors.fill: parent
                    anchors.leftMargin: 7; anchors.rightMargin: 7
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    text: customizer.folder.folderColorKey
                    color: Theme.foreground
                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10)
                    onAccepted: customizer.folder.applyHexColor(text)
                    Text {
                        visible: !hexIn.text
                        anchors.verticalCenter: parent.verticalCenter
                        text: "#4A90E2"
                        color: Theme.outline; font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10)
                    }
                }
            }

            Rectangle {
                Layout.preferredWidth: 42
                Layout.preferredHeight: 24
                radius: Config.cornerRadius
                color: setCMouse.containsMouse ? Theme.primary : Theme.surface_variant
                border.width: 1; border.color: Theme.outline_variant
                Text {
                    anchors.centerIn: parent; text: "Apply"
                    color: setCMouse.containsMouse ? Theme.on_primary : Theme.foreground
                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9); font.bold: true
                }
                MouseArea {
                    id: setCMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: customizer.folder.applyHexColor(hexIn.text)
                }
            }
        }

        Rectangle { Layout.fillWidth: true; height: 1; color: Theme.outline_variant }

        // Footer actions: Open | Hide | Remove Reference (never deletes disk folder)
        RowLayout {
            Layout.fillWidth: true
            spacing: 5
            Rectangle {
                Layout.fillWidth: true; Layout.preferredHeight: 24; radius: Config.cornerRadius
                color: opM.containsMouse ? Theme.alpha(Theme.primary, 0.2) : Theme.surface_variant
                Text { anchors.centerIn: parent; text: "󰏌 Open"; color: Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10) }
                MouseArea {
                    id: opM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: { customizer.folder.customizerOpen = false; customizer.folder.openInFileManager(); }
                }
            }
            Rectangle {
                Layout.fillWidth: true; Layout.preferredHeight: 24; radius: Config.cornerRadius
                color: hdM.containsMouse ? Theme.surface_variant : "transparent"
                border.width: 1; border.color: Theme.outline_variant
                Text { anchors.centerIn: parent; text: "󰈉 Hide"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10) }
                MouseArea {
                    id: hdM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: { customizer.folder.customizerOpen = false; customizer.folder.closeRequested(); }
                }
            }
            Rectangle {
                Layout.fillWidth: true; Layout.preferredHeight: 24; radius: Config.cornerRadius
                color: rmM.containsMouse ? Theme.alpha(Theme.error, 0.25) : Theme.surface_variant
                Text { anchors.centerIn: parent; text: "󰆴 Unpin"; color: rmM.containsMouse ? Theme.error : Theme.foreground; font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10) }
                MouseArea {
                    id: rmM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: { customizer.folder.customizerOpen = false; customizer.folder.removeRequested(); }
                }
            }
        }
    }
}
