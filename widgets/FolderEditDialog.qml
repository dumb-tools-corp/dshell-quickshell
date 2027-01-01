import QtQuick
import QtQuick.Layouts
import "WidgetCatalog.js" as Catalog
import "DesktopEntityModel.js" as EntityModel
import ".."

// Brutalist right-click Folder Customizer popover:
// Live preview + inline rename header, 2-tab ICON / COLOR editor, and structural action bar.
Rectangle {
    id: customizer

    required property var folder

    property int activeTab: 0 // 0 = ICON, 1 = COLOR
    property real animProgress: 0.0

    readonly property bool isOpen: !!(folder && folder.customizerOpen)
    readonly property var _clampedPos: folder
        ? EntityModel.clampMenuRelativeToAnchor(
            folder.x, folder.y, folder.width, width, height,
            folder.boundsWidth, folder.boundsHeight,
            { top: ShellGeometry.desktopSafeTop, bottom: ShellGeometry.desktopSafeBottom, left: ShellGeometry.desktopSafeLeft, right: ShellGeometry.desktopSafeRight },
            10)
        : ({ opensLeft: false, x: 106, y: 0 })
    readonly property bool opensLeft: _clampedPos.opensLeft

    onIsOpenChanged: {
        if (isOpen) {
            closeAnim.stop();
            animProgress = 0.0;
            openAnim.restart();
        } else {
            openAnim.stop();
            closeAnim.restart();
        }
    }

    NumberAnimation {
        id: openAnim
        target: customizer
        property: "animProgress"
        from: 0.0
        to: 1.0
        duration: 190
        easing.type: Easing.OutExpo
    }

    NumberAnimation {
        id: closeAnim
        target: customizer
        property: "animProgress"
        to: 0.0
        duration: 110
        easing.type: Easing.OutCubic
    }

    visible: customizer.isOpen || customizer.animProgress > 0.001
    enabled: customizer.isOpen
    z: 50
    width: 264
    height: rootCol.implicitHeight
    x: customizer._clampedPos.x
    y: customizer._clampedPos.y
    opacity: Math.min(1.0, customizer.animProgress * 1.45)
    transform: [
        Scale {
            origin.x: customizer.opensLeft ? customizer.width : 0
            origin.y: 16
            xScale: 0.94 + 0.06 * customizer.animProgress
            yScale: 0.90 + 0.10 * customizer.animProgress
        },
        Translate {
            x: (1.0 - customizer.animProgress) * (customizer.opensLeft ? 6 : -6)
        }
    ]

    radius: Theme.popupRadius
    color: Theme.surface
    border.width: Theme.popupBorderWidth
    border.color: Theme.popupBorderColor

    // Absorb stray clicks inside the popover
    MouseArea { anchors.fill: parent }

    ColumnLayout {
        id: rootCol
        width: parent.width
        spacing: 0

        // ---- Header: live icon swatch + inline-editable label + path + close ----
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 54

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 8
                spacing: 10

                // Live folder badge preview
                Rectangle {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    radius: Theme.controlRadius
                    color: customizer.folder.accentColor
                    Behavior on color { ColorAnimation { duration: 120; easing.type: Easing.OutCubic } }

                    Text {
                        anchors.centerIn: parent
                        text: customizer.folder.resolvedFolderIcon
                        color: customizer.folder.glyphOnFolder
                        font.family: customizer.folder.folderIconUsesLucideFont ? Theme.iconFontFor(customizer.folder.folderIcon) : Theme.fontFamily
                        font.pixelSize: Theme.sf(15)
                    }
                }

                // Inline-editable label + path
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 20

                        TextInput {
                            id: labelIn
                            anchors.fill: parent
                            anchors.rightMargin: 16
                            verticalAlignment: TextInput.AlignVCenter
                            clip: true
                            selectByMouse: true
                            text: customizer.folder.folderLabel
                            color: Theme.foreground
                            selectionColor: Theme.primary
                            selectedTextColor: Theme.on_primary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.bold: true
                            onAccepted: {
                                customizer.folder.applyCustomLabel(text);
                                labelIn.focus = false;
                            }
                            onEditingFinished: customizer.folder.applyCustomLabel(text)
                            Keys.onEscapePressed: customizer.folder.customizerOpen = false
                        }

                        BaseIcon {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            icon: "pencil"
                            size: Theme.sf(11)
                            color: labelIn.activeFocus ? customizer.folder.accentColor : Theme.outline
                            opacity: (labelIn.activeFocus || labelHover.hovered) ? 0.95 : 0.4
                            Behavior on opacity { NumberAnimation { duration: 90 } }
                        }

                        // Subtle underline cue when hovering or actively renaming
                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: 1
                            color: labelIn.activeFocus ? customizer.folder.accentColor : Theme.outline_variant
                            opacity: (labelIn.activeFocus || labelHover.hovered) ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 90 } }
                        }

                        HoverHandler { id: labelHover }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: Config.tildePath(customizer.folder.rootPath)
                        elide: Text.ElideMiddle
                        color: Theme.on_surface_variant
                        opacity: 0.72
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(9)
                    }
                }

                // Close button
                Rectangle {
                    Layout.preferredWidth: 26
                    Layout.preferredHeight: 26
                    radius: Theme.controlRadius
                    color: closeM.containsMouse ? Theme.surfaceContainerHigh : "transparent"
                    Behavior on color { ColorAnimation { duration: 80 } }

                    BaseIcon {
                        anchors.centerIn: parent
                        icon: "x"
                        size: Theme.sf(14)
                        color: closeM.containsMouse ? Theme.foreground : Theme.on_surface_variant
                    }

                    MouseArea {
                        id: closeM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: customizer.folder.customizerOpen = false
                    }
                }
            }
        }

        // Hairline divider
        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.outline_variant }

        // ---- Segmented 2-Tab Bar: ICON | COLOR ----
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            spacing: 0

            TabButton {
                label: "ICON"
                active: customizer.activeTab === 0
                onClicked: customizer.activeTab = 0
            }

            Rectangle {
                Layout.preferredWidth: 1
                Layout.fillHeight: true
                color: Theme.outline_variant
            }

            TabButton {
                label: "COLOR"
                active: customizer.activeTab === 1
                onClicked: customizer.activeTab = 1
            }
        }

        // Hairline divider
        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.outline_variant }

        // ---- Tab Content Area ----
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: (customizer.activeTab === 0 ? iconPane.implicitHeight : colorPane.implicitHeight) + 24

            // TAB 0: ICON GRID + CUSTOM GLYPH
            ColumnLayout {
                id: iconPane
                visible: customizer.activeTab === 0
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 12
                spacing: 10

                GridLayout {
                    Layout.fillWidth: true
                    columns: 6
                    columnSpacing: 2
                    rowSpacing: 2

                    Repeater {
                        model: Catalog.FOLDER_ICONS
                        delegate: Rectangle {
                            id: iconCell
                            required property var modelData
                            readonly property bool sel: Theme.icon(customizer.folder.folderIcon) === Theme.icon(modelData.glyph)
                            Layout.fillWidth: true
                            Layout.preferredHeight: 32
                            radius: Theme.controlRadius
                            color: sel
                                ? Theme.alpha(customizer.folder.accentColor, 0.20)
                                : (iconM.containsMouse ? Theme.surfaceContainerHigh : "transparent")
                            border.width: sel ? 1 : 0
                            border.color: sel ? customizer.folder.accentColor : "transparent"
                            Behavior on color { ColorAnimation { duration: 80 } }

                            BaseIcon {
                                anchors.centerIn: parent
                                icon: iconCell.modelData.glyph
                                size: Theme.sf(15)
                                color: iconCell.sel ? customizer.folder.accentColor : Theme.foreground
                            }

                            MouseArea {
                                id: iconM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Config.updateDesktopFolder(customizer.folder.folderId, { icon: iconCell.modelData.glyph })
                            }
                        }
                    }
                }

                // Brutalist split-cell custom glyph / emoji input
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 28
                    radius: Theme.controlRadius
                    color: Theme.background
                    border.width: 1
                    border.color: glyphIn.activeFocus ? customizer.folder.accentColor : Theme.outline_variant

                    RowLayout {
                        anchors.fill: parent
                        spacing: 0

                        TextInput {
                            id: glyphIn
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            leftPadding: 8
                            rightPadding: 8
                            verticalAlignment: TextInput.AlignVCenter
                            clip: true
                            color: Theme.foreground
                            selectionColor: Theme.primary
                            selectedTextColor: Theme.on_primary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            onAccepted: {
                                if (customizer.folder.applyCustomGlyph(text)) text = "";
                            }
                            Keys.onEscapePressed: customizer.folder.customizerOpen = false

                            Text {
                                visible: !glyphIn.text
                                anchors.left: parent.left
                                anchors.leftMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Custom glyph or emoji…"
                                color: Theme.outline
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(10)
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 1
                            Layout.fillHeight: true
                            color: glyphIn.activeFocus ? customizer.folder.accentColor : Theme.outline_variant
                        }

                        Rectangle {
                            Layout.preferredWidth: 46
                            Layout.fillHeight: true
                            color: setGMouse.containsMouse ? customizer.folder.accentColor : Theme.surfaceContainerLow
                            Behavior on color { ColorAnimation { duration: 80 } }

                            Text {
                                anchors.centerIn: parent
                                text: "SET"
                                color: setGMouse.containsMouse ? customizer.folder.glyphOnFolder : Theme.foreground
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(9)
                                font.bold: true
                                font.letterSpacing: 0.8
                            }

                            MouseArea {
                                id: setGMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (customizer.folder.applyCustomGlyph(glyphIn.text)) glyphIn.text = "";
                                }
                            }
                        }
                    }
                }
            }

            // TAB 1: COLOR SWATCHES + CUSTOM HEX
            ColumnLayout {
                id: colorPane
                visible: customizer.activeTab === 1
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 12
                spacing: 10

                GridLayout {
                    Layout.fillWidth: true
                    columns: 8
                    columnSpacing: 4
                    rowSpacing: 4

                    Repeater {
                        model: Catalog.FOLDER_COLORS
                        delegate: Rectangle {
                            id: swatch
                            required property string modelData
                            readonly property color cVal: Catalog.resolveFolderColor(modelData)
                            readonly property bool sel: Catalog.resolveFolderColor(customizer.folder.folderColorKey).toLowerCase() === modelData.toLowerCase()
                            Layout.fillWidth: true
                            Layout.preferredHeight: 24
                            radius: Theme.controlRadius
                            color: swatch.cVal
                            border.width: swatch.sel ? 2 : (swatchM.containsMouse ? 1 : 0)
                            border.color: Theme.foreground

                            // Crisp centered inner pip on selected swatch
                            Rectangle {
                                visible: swatch.sel
                                anchors.centerIn: parent
                                width: 6
                                height: 6
                                color: (swatch.cVal.r * 0.299 + swatch.cVal.g * 0.587 + swatch.cVal.b * 0.114) > 0.65
                                    ? "#0A0A0A"
                                    : "#FAFAFA"
                            }

                            MouseArea {
                                id: swatchM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    const picked = swatch.modelData;
                                    hexIn.text = picked;
                                    Config.updateDesktopFolder(customizer.folder.folderId, { colorKey: picked });
                                }
                            }
                        }
                    }
                }

                // Brutalist split-cell custom #RRGGBB hex input
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 28
                    radius: Theme.controlRadius
                    color: Theme.background
                    border.width: 1
                    border.color: hexIn.activeFocus ? customizer.folder.accentColor : Theme.outline_variant

                    RowLayout {
                        anchors.fill: parent
                        spacing: 0

                        // Live color preview cell
                        Rectangle {
                            Layout.preferredWidth: 26
                            Layout.fillHeight: true
                            color: customizer.folder.accentColor
                            Behavior on color { ColorAnimation { duration: 120 } }
                        }

                        Rectangle {
                            Layout.preferredWidth: 1
                            Layout.fillHeight: true
                            color: hexIn.activeFocus ? customizer.folder.accentColor : Theme.outline_variant
                        }

                        TextInput {
                            id: hexIn
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            leftPadding: 8
                            rightPadding: 8
                            verticalAlignment: TextInput.AlignVCenter
                            clip: true
                            selectByMouse: true
                            text: customizer.folder.folderColorKey
                            color: Theme.foreground
                            selectionColor: Theme.primary
                            selectedTextColor: Theme.on_primary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            onAccepted: customizer.folder.applyHexColor(text)
                            Keys.onEscapePressed: customizer.folder.customizerOpen = false

                            Text {
                                visible: !hexIn.text
                                anchors.left: parent.left
                                anchors.leftMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                text: "#4A90E2"
                                color: Theme.outline
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(10)
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 1
                            Layout.fillHeight: true
                            color: hexIn.activeFocus ? customizer.folder.accentColor : Theme.outline_variant
                        }

                        Rectangle {
                            Layout.preferredWidth: 52
                            Layout.fillHeight: true
                            color: setCMouse.containsMouse ? customizer.folder.accentColor : Theme.surfaceContainerLow
                            Behavior on color { ColorAnimation { duration: 80 } }

                            Text {
                                anchors.centerIn: parent
                                text: "APPLY"
                                color: setCMouse.containsMouse ? customizer.folder.glyphOnFolder : Theme.foreground
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(9)
                                font.bold: true
                                font.letterSpacing: 0.8
                            }

                            MouseArea {
                                id: setCMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: customizer.folder.applyHexColor(hexIn.text)
                            }
                        }
                    }
                }
            }
        }

        // Hairline divider
        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.outline_variant }

        // ---- Structural Split-Cell Footer Action Bar ----
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 34
            spacing: 0

            FooterAction {
                icon: "external-link"
                label: "Open"
                onClicked: {
                    customizer.folder.customizerOpen = false;
                    customizer.folder.openInFileManager();
                }
            }

            Rectangle {
                visible: !customizer.folder.isFile
                Layout.preferredWidth: 1
                Layout.fillHeight: true
                color: Theme.outline_variant
            }

            FooterAction {
                visible: !customizer.folder.isFile
                icon: "eye"
                label: "Peek"
                onClicked: customizer.folder.toggleQuickPeek()
            }

            Rectangle {
                Layout.preferredWidth: 1
                Layout.fillHeight: true
                color: Theme.outline_variant
            }

            FooterAction {
                icon: "eye-off"
                label: "Hide"
                muted: true
                onClicked: {
                    customizer.folder.customizerOpen = false;
                    customizer.folder.closeRequested();
                }
            }

            Rectangle {
                Layout.preferredWidth: 1
                Layout.fillHeight: true
                color: Theme.outline_variant
            }

            FooterAction {
                icon: "trash-2"
                label: "Unpin"
                danger: true
                onClicked: {
                    customizer.folder.customizerOpen = false;
                    customizer.folder.removeRequested();
                }
            }
        }
    }

    component TabButton: Rectangle {
        id: tabBtn
        property string label: ""
        property bool active: false
        signal clicked()

        Layout.fillWidth: true
        Layout.fillHeight: true
        color: tabBtn.active
            ? Theme.surfaceContainerLow
            : (tabM.containsMouse ? Theme.surfaceContainerHigh : "transparent")
        Behavior on color { ColorAnimation { duration: 80 } }

        Text {
            anchors.centerIn: parent
            text: tabBtn.label
            color: tabBtn.active ? Theme.foreground : Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(9)
            font.bold: true
            font.letterSpacing: 1.1
        }

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 2
            color: customizer.folder.accentColor
            opacity: tabBtn.active ? 1.0 : 0.0
            Behavior on opacity { NumberAnimation { duration: 100 } }
        }

        MouseArea {
            id: tabM
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tabBtn.clicked()
        }
    }

    component FooterAction: Rectangle {
        id: actBtn
        property string icon: ""
        property string label: ""
        property bool muted: false
        property bool danger: false
        signal clicked()

        Layout.fillWidth: true
        Layout.fillHeight: true
        color: actM.containsMouse
            ? (actBtn.danger ? Theme.alpha(Theme.error, 0.16) : Theme.surfaceContainerHigh)
            : "transparent"
        Behavior on color { ColorAnimation { duration: 80 } }

        RowLayout {
            anchors.centerIn: parent
            spacing: 4

            BaseIcon {
                icon: actBtn.icon
                size: Theme.sf(12)
                color: (actM.containsMouse && actBtn.danger) ? Theme.error
                     : (actBtn.muted ? Theme.on_surface_variant : Theme.foreground)
            }

            Text {
                text: actBtn.label
                color: (actM.containsMouse && actBtn.danger) ? Theme.error
                     : (actBtn.muted ? Theme.on_surface_variant : Theme.foreground)
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                font.bold: actM.containsMouse && !actBtn.muted
            }
        }

        MouseArea {
            id: actM
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: actBtn.clicked()
        }
    }
}
