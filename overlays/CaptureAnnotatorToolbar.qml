import QtQuick
import QtQuick.Layouts
import ".."

// Top toolbar for CaptureAnnotatorWindow (tool picker, color swatches,
// stroke width presets, undo/redo, save/pin, and close button).
Rectangle {
    id: edToolbar

    property int availWidth: 640
    property string activeTool: "arrow"
    property string activeColor: "#ef4444"
    property int strokeWidth: 4
    property bool canUndo: false
    property bool canRedo: false
    property bool saving: false

    signal toolSelected(string tool)
    signal colorSelected(string color)
    signal strokeWidthSelected(int width)
    signal undoRequested()
    signal redoRequested()
    signal saveRequested(bool alsoPin)
    signal closeRequested()

    width: Math.min(edBarRow.implicitWidth + 24, availWidth)
    height: Math.max(36, Config.barHeight)
    radius: Config.cornerRadius
    color: Theme.alpha(Theme.surface, 0.96)
    border.width: 1
    border.color: Theme.popupBorderColor
    clip: true

    Flickable {
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        contentWidth: edBarRow.implicitWidth
        contentHeight: height
        flickableDirection: Flickable.HorizontalFlick
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        RowLayout {
            id: edBarRow
            x: Math.max(0, Math.round((parent.width - implicitWidth) / 2))
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            Repeater {
                model: [
                    { id: "arrow",     glyph: "󰁜", label: "Arrow", key: "A" },
                    { id: "rect",      glyph: "󰄮", label: "Box",   key: "R" },
                    { id: "pen",       glyph: "󰏫", label: "Pen",   key: "P" },
                    { id: "highlight", glyph: "󰸱", label: "Mark",  key: "H" },
                    { id: "blur",      glyph: "󰂵", label: "Blur",  key: "B" },
                    { id: "text",      glyph: "󰊄", label: "Text",  key: "T" }
                ]
                delegate: Rectangle {
                    id: tBtn
                    required property var modelData
                    readonly property bool sel: edToolbar.activeTool === modelData.id
                    implicitWidth: tRow.implicitWidth + 12
                    height: 26
                    radius: Config.cornerRadius
                    color: sel ? Theme.primary : (tM.containsMouse ? Theme.surface_variant : "transparent")
                    Accessible.role: Accessible.Button
                    Accessible.name: modelData.label + " tool (" + modelData.key + ")"
                    Row {
                        id: tRow
                        anchors.centerIn: parent
                        spacing: 4
                        Text {
                            text: tBtn.modelData.glyph
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            color: tBtn.sel ? Theme.on_primary : Theme.foreground
                        }
                        Text {
                            text: tBtn.modelData.label
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
                            font.bold: tBtn.sel
                            color: tBtn.sel ? Theme.on_primary : Theme.foreground
                        }
                    }
                    MouseArea {
                        id: tM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: edToolbar.toolSelected(tBtn.modelData.id)
                    }
                }
            }

            Rectangle { width: 1; height: 20; color: Theme.outline_variant }

            Repeater {
                model: ["#ef4444", "#f59e0b", "#22c55e", "#3b82f6", "#ffffff", "#111111"]
                delegate: Rectangle {
                    required property string modelData
                    width: 18
                    height: 18
                    radius: Config.cornerRadius
                    color: modelData
                    border.width: edToolbar.activeColor === modelData ? 2 : 1
                    border.color: edToolbar.activeColor === modelData ? Theme.primary : Theme.outline
                    Accessible.role: Accessible.Button
                    Accessible.name: "Stroke color " + modelData
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: edToolbar.colorSelected(modelData)
                    }
                }
            }

            Rectangle { width: 1; height: 20; color: Theme.outline_variant }

            // Stroke width quick presets (S / M / L)
            Repeater {
                model: [
                    { label: "S", val: 2 },
                    { label: "M", val: 4 },
                    { label: "L", val: 8 }
                ]
                delegate: Rectangle {
                    id: swBtn
                    required property var modelData
                    readonly property bool sel: edToolbar.strokeWidth === modelData.val
                    width: 22
                    height: 24
                    radius: Config.cornerRadius
                    color: sel ? Theme.primary : (swM.containsMouse ? Theme.surface_variant : "transparent")
                    border.width: 1
                    border.color: sel ? Theme.primary : Theme.outline_variant
                    Accessible.role: Accessible.Button
                    Accessible.name: "Stroke width " + modelData.label
                    Text {
                        anchors.centerIn: parent
                        text: swBtn.modelData.label
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
                        font.bold: true
                        color: swBtn.sel ? Theme.on_primary : Theme.foreground
                    }
                    MouseArea {
                        id: swM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: edToolbar.strokeWidthSelected(swBtn.modelData.val)
                    }
                }
            }

            Rectangle { width: 1; height: 20; color: Theme.outline_variant }

            // Undo
            Rectangle {
                width: 28
                height: 26
                radius: Config.cornerRadius
                color: (edToolbar.canUndo && uM.containsMouse) ? Theme.surface_variant : "transparent"
                Accessible.role: Accessible.Button
                Accessible.name: "Undo (Ctrl+Z)"
                Text {
                    anchors.centerIn: parent
                    text: Theme.icon("󰕌")
                    font.family: Theme.iconFontFor("󰕌")
                    font.pixelSize: Theme.fontSizeSmall + 1
                    color: edToolbar.canUndo ? Theme.foreground : Theme.outline
                }
                MouseArea {
                    id: uM
                    anchors.fill: parent
                    enabled: edToolbar.canUndo
                    hoverEnabled: true
                    cursorShape: edToolbar.canUndo ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: edToolbar.undoRequested()
                }
            }

            // Redo
            Rectangle {
                width: 28
                height: 26
                radius: Config.cornerRadius
                color: (edToolbar.canRedo && rM.containsMouse) ? Theme.surface_variant : "transparent"
                Accessible.role: Accessible.Button
                Accessible.name: "Redo (Ctrl+Shift+Z)"
                Text {
                    anchors.centerIn: parent
                    text: Theme.icon("󰑎")
                    font.family: Theme.iconFontFor("󰑎")
                    font.pixelSize: Theme.fontSizeSmall + 1
                    color: edToolbar.canRedo ? Theme.foreground : Theme.outline
                }
                MouseArea {
                    id: rM
                    anchors.fill: parent
                    enabled: edToolbar.canRedo
                    hoverEnabled: true
                    cursorShape: edToolbar.canRedo ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: edToolbar.redoRequested()
                }
            }

            Rectangle {
                implicitWidth: 96
                height: 26
                radius: Config.cornerRadius
                opacity: edToolbar.saving ? 0.65 : 1.0
                color: Theme.primary
                Accessible.role: Accessible.Button
                Accessible.name: "Save and copy annotated image"
                Text {
                    anchors.centerIn: parent
                    textFormat: edToolbar.saving ? Text.PlainText : Text.StyledText
                    text: edToolbar.saving ? "Saving…" : Theme.iconLabel("check", "Save & Copy")
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
                    font.bold: true
                    color: Theme.on_primary
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: !edToolbar.saving
                    cursorShape: Qt.PointingHandCursor
                    onClicked: edToolbar.saveRequested(false)
                }
            }

            Rectangle {
                implicitWidth: 56
                height: 26
                radius: Config.cornerRadius
                opacity: edToolbar.saving ? 0.65 : 1.0
                color: spM.containsMouse ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.7)
                border.width: 1
                border.color: Theme.outline_variant
                Accessible.role: Accessible.Button
                Accessible.name: "Save and pin annotated image"
                Text {
                    anchors.centerIn: parent
                    textFormat: Text.StyledText
                    text: Theme.iconLabel("pin", "Pin")
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
                    color: Theme.foreground
                }
                MouseArea {
                    id: spM
                    anchors.fill: parent
                    enabled: !edToolbar.saving
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: edToolbar.saveRequested(true)
                }
            }

            Rectangle {
                width: 26
                height: 26
                radius: Config.cornerRadius
                color: xM.containsMouse ? Theme.alpha(Theme.error, 0.22) : "transparent"
                Accessible.role: Accessible.Button
                Accessible.name: "Close annotation editor"
                Text {
                    anchors.centerIn: parent
                    text: Theme.icon("󰅖")
                    font.family: Theme.iconFontFor("󰅖")
                    font.pixelSize: Theme.fontSizeSmall + 1
                    color: Theme.on_surface_variant
                }
                MouseArea {
                    id: xM
                    anchors.fill: parent
                    enabled: !edToolbar.saving
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: edToolbar.closeRequested()
                }
            }
        }
    }
}
