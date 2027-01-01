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
    radius: Theme.windowRounding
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
            width: implicitWidth
            height: implicitHeight
            x: Math.max(0, Math.round((parent.width - implicitWidth) / 2))
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            Repeater {
                model: [
                    { id: "arrow",     glyph: "arrow-up-right", label: "Arrow", key: "A" },
                    { id: "rect",      glyph: "square", label: "Box",   key: "R" },
                    { id: "pen",       glyph: "pencil", label: "Pen",   key: "P" },
                    { id: "highlight", glyph: "pen-tool", label: "Mark",  key: "H" },
                    { id: "blur",      glyph: "sparkles", label: "Blur",  key: "B" },
                    { id: "text",      glyph: "scan-text", label: "Text",  key: "T" }
                ]
                delegate: Rectangle {
                    id: tBtn
                    required property var modelData
                    readonly property bool sel: edToolbar.activeTool === modelData.id
                    activeFocusOnTab: true
                    implicitWidth: tRow.implicitWidth + 12
                    height: 32
                    radius: Theme.windowRounding
                    color: sel ? Theme.primary : (tHover.hovered ? Theme.surface_variant : "transparent")
                    Accessible.role: Accessible.Button
                    Accessible.name: modelData.label + " tool (" + modelData.key + ")"
                    Keys.onReturnPressed: edToolbar.toolSelected(tBtn.modelData.id)
                    Keys.onSpacePressed: edToolbar.toolSelected(tBtn.modelData.id)
                    Row {
                        id: tRow
                        anchors.centerIn: parent
                        spacing: 4
                        Text {
                            text: Theme.icon(tBtn.modelData.glyph)
                            font.family: Theme.iconFontFor(tBtn.modelData.glyph)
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
                    HoverHandler {
                        id: tHover
                    }
                    TapHandler {
                        onTapped: edToolbar.toolSelected(tBtn.modelData.id)
                    }
                }
            }

            Rectangle { width: 1; height: 20; color: Theme.outline_variant }

            Repeater {
                model: ["#ef4444", "#f59e0b", "#22c55e", "#3b82f6", "#ffffff", "#111111"]
                delegate: Rectangle {
                    id: colorHitTarget
                    required property string modelData
                    width: 32
                    height: 32
                    color: "transparent"
                    Accessible.role: Accessible.Button
                    Accessible.name: "Stroke color " + modelData

                    Rectangle {
                        anchors.centerIn: parent
                        width: 18
                        height: 18
                        radius: Theme.windowRounding
                        color: colorHitTarget.modelData
                        border.width: edToolbar.activeColor === colorHitTarget.modelData ? 2 : 1
                        border.color: edToolbar.activeColor === colorHitTarget.modelData ? Theme.primary : Theme.outline
                    }

                    TapHandler {
                        onTapped: edToolbar.colorSelected(colorHitTarget.modelData)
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
                    width: 32
                    height: 32
                    radius: Theme.windowRounding
                    color: sel ? Theme.primary : (swHover.hovered ? Theme.surface_variant : "transparent")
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
                    HoverHandler { id: swHover }
                    TapHandler {
                        onTapped: edToolbar.strokeWidthSelected(swBtn.modelData.val)
                    }
                }
            }

            Rectangle { width: 1; height: 20; color: Theme.outline_variant }

            // Undo
            Rectangle {
                width: 32
                height: 32
                radius: Theme.windowRounding
                color: (edToolbar.canUndo && uHover.hovered) ? Theme.surface_variant : "transparent"
                Accessible.role: Accessible.Button
                Accessible.name: "Undo (Ctrl+Z)"
                Text {
                    anchors.centerIn: parent
                    text: Theme.icon("undo-2")
                    font.family: Theme.iconFontFor("undo-2")
                    font.pixelSize: Theme.fontSizeSmall + 1
                    color: edToolbar.canUndo ? Theme.foreground : Theme.outline
                }
                HoverHandler { id: uHover }
                TapHandler {
                    enabled: edToolbar.canUndo
                    onTapped: edToolbar.undoRequested()
                }
            }

            // Redo
            Rectangle {
                width: 32
                height: 32
                radius: Theme.windowRounding
                color: (edToolbar.canRedo && rHover.hovered) ? Theme.surface_variant : "transparent"
                Accessible.role: Accessible.Button
                Accessible.name: "Redo (Ctrl+Shift+Z)"
                Text {
                    anchors.centerIn: parent
                    text: Theme.icon("redo-2")
                    font.family: Theme.iconFontFor("redo-2")
                    font.pixelSize: Theme.fontSizeSmall + 1
                    color: edToolbar.canRedo ? Theme.foreground : Theme.outline
                }
                HoverHandler { id: rHover }
                TapHandler {
                    enabled: edToolbar.canRedo
                    onTapped: edToolbar.redoRequested()
                }
            }

            Rectangle {
                implicitWidth: 104
                height: 26
                radius: Theme.windowRounding
                opacity: edToolbar.saving ? 0.65 : 1.0
                color: Theme.primary
                Accessible.role: Accessible.Button
                Accessible.name: "Save and copy annotated image"
                Row {
                    anchors.centerIn: parent
                    spacing: Theme.spaceXS

                    BaseIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !edToolbar.saving
                        icon: "check"
                        size: Theme.sf(12)
                        color: Theme.on_primary
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: edToolbar.saving ? "Saving…" : "Save & Copy"
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
                        font.bold: true
                        color: Theme.on_primary
                    }
                }
                TapHandler {
                    enabled: !edToolbar.saving
                    onTapped: edToolbar.saveRequested(false)
                }
            }

            Rectangle {
                implicitWidth: 60
                height: 26
                radius: Theme.windowRounding
                opacity: edToolbar.saving ? 0.65 : 1.0
                color: spHover.hovered ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.7)
                border.width: 1
                border.color: Theme.outline_variant
                Accessible.role: Accessible.Button
                Accessible.name: "Save and pin annotated image"
                Row {
                    anchors.centerIn: parent
                    spacing: Theme.spaceXS

                    BaseIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        icon: "pin"
                        size: Theme.sf(12)
                        color: Theme.foreground
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Pin"
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
                        color: Theme.foreground
                    }
                }
                HoverHandler { id: spHover }
                TapHandler {
                    enabled: !edToolbar.saving
                    onTapped: edToolbar.saveRequested(true)
                }
            }

            Rectangle {
                width: 32
                height: 32
                radius: Theme.windowRounding
                color: xHover.hovered ? Theme.alpha(Theme.error, 0.22) : "transparent"
                Accessible.role: Accessible.Button
                Accessible.name: "Close annotation editor"
                Text {
                    anchors.centerIn: parent
                    text: Theme.icon("x")
                    font.family: Theme.iconFontFor("x")
                    font.pixelSize: Theme.fontSizeSmall + 1
                    color: Theme.on_surface_variant
                }
                HoverHandler { id: xHover }
                TapHandler {
                    enabled: !edToolbar.saving
                    onTapped: edToolbar.closeRequested()
                }
            }
        }
    }
}
