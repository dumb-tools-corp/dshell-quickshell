import QtQuick
import QtQuick.Layouts
import ".."

// Modular preview pane for Launcher results:
// - Image / PDF / Note page preview (`kind === "image"`) + optional OCR excerpt
// - Interactive HTML preview mode (`kind === "html"`) with Rendered / Source switcher
// - Scrollable text / web / snippet preview (`kind === "text"`)
// - Metadata info table + compact secondary shortcut hints
Rectangle {
    id: pane

    property var previewData: ({ kind: "none", key: "" })
    property bool showShortcuts: true
    property string htmlMode: "rendered"   // "rendered" | "source"

    readonly property bool isHtml: pane.previewData.kind === "html"
    readonly property bool htmlHasThumb: isHtml && !!pane.previewData.source && String(pane.previewData.source).length > 0
    readonly property bool showImageBlock: pane.previewData.kind === "image" || (isHtml && htmlMode === "rendered" && htmlHasThumb)
    readonly property bool showTextBlock: pane.previewData.kind === "text"
        || (isHtml && (htmlMode === "source" || !htmlHasThumb))
    readonly property bool showOcrBelowImage: (pane.previewData.kind === "image" || (isHtml && htmlMode === "rendered" && htmlHasThumb))
        && !!pane.previewData.ocrText && String(pane.previewData.ocrText).length > 0

    color: "transparent"

    Rectangle {
        anchors.left: parent.left
        width: 1
        height: parent.height
        color: Theme.outline_variant
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        // ---- HTML Preview Mode Switcher (Rendered vs Source)
        RowLayout {
            visible: pane.isHtml
            Layout.fillWidth: true
            spacing: 6

            M3Icon {
                icon: "language"
                size: Theme.sf(14)
                color: Theme.primary
            }

            Text {
                Layout.fillWidth: true
                text: pane.previewData.loading ? "Rendering HTML…" : "HTML Preview"
                elide: Text.ElideRight
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                font.bold: true
                color: Theme.on_surface_variant
            }

            Row {
                spacing: 4
                Repeater {
                    model: [
                        { id: "rendered", label: "Preview" },
                        { id: "source",   label: "Source" }
                    ]
                    delegate: Rectangle {
                        id: modeChip
                        required property var modelData
                        readonly property bool sel: pane.htmlMode === modelData.id
                        width: modeTxt.implicitWidth + 12
                        height: 20
                        radius: Theme.radiusPill
                        color: sel ? Theme.primary : (modeM.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh)
                        border.width: 1
                        border.color: sel ? Theme.primary : Theme.outline_variant
                        Accessible.role: Accessible.RadioButton
                        Accessible.checked: sel
                        Accessible.name: "HTML " + modeChip.modelData.label + " mode"

                        Text {
                            id: modeTxt
                            anchors.centerIn: parent
                            text: modeChip.modelData.label
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(9)
                            font.bold: modeChip.sel
                            color: modeChip.sel ? Theme.on_primary : Theme.foreground
                        }

                        MouseArea {
                            id: modeM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: pane.htmlMode = modeChip.modelData.id
                        }
                    }
                }
            }
        }

        // ---- Image / PDF / Note / Rendered HTML page preview
        Rectangle {
            visible: pane.showImageBlock
            Layout.fillWidth: true
            Layout.preferredHeight: pane.previewData.isPage
                ? (pane.showOcrBelowImage ? 210 : 270)
                : (pane.showOcrBelowImage ? 150 : 190)
            radius: Theme.cardRadius
            color: pane.previewData.isPage ? "#f5f5f7" : Theme.surfaceContainerHigh
            clip: true
            Image {
                id: previewImg
                anchors.fill: parent
                anchors.margins: 3
                source: pane.showImageBlock ? String(pane.previewData.source || "") : ""
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                cache: false
                sourceSize.width: 640
                sourceSize.height: 520
            }
            ColumnLayout {
                visible: previewImg.status !== Image.Ready
                anchors.centerIn: parent
                spacing: 6
                M3Icon {
                    Layout.alignment: Qt.AlignHCenter
                    icon: previewImg.status === Image.Error ? "broken_image" : "image"
                    color: pane.previewData.isPage ? "#666670" : Theme.on_surface_variant
                    size: Theme.sf(24)
                }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: previewImg.status === Image.Error ? "Preview unavailable" : "Loading preview…"
                    color: pane.previewData.isPage ? "#666670" : Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }
            }
        }

        // Optional OCR / readable text excerpt below image or rendered HTML preview
        Rectangle {
            visible: pane.showOcrBelowImage
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: Theme.cardRadius
            color: Theme.surface_variant
            border.width: 1
            border.color: Theme.outline_variant
            clip: true
            Flickable {
                anchors.fill: parent
                anchors.margins: 8
                contentWidth: width
                contentHeight: ocrTextItem.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                clip: true
                Text {
                    id: ocrTextItem
                    width: parent.width
                    text: String(pane.previewData.ocrText || "")
                    wrapMode: Text.Wrap
                    color: Theme.on_surface
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }
            }
        }

        // ---- Scrollable text / HTML source / web / snippet preview
        Rectangle {
            visible: pane.showTextBlock
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: Theme.cardRadius
            color: Theme.surface_variant
            border.width: 1
            border.color: Theme.outline_variant
            clip: true
            Flickable {
                anchors.fill: parent
                anchors.margins: 10
                contentWidth: width
                contentHeight: bodyText.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                clip: true
                Text {
                    id: bodyText
                    width: parent.width
                    text: {
                        if (pane.isHtml) {
                            return pane.htmlMode === "source"
                                ? String(pane.previewData.htmlSource || pane.previewData.ocrText || "")
                                : String(pane.previewData.ocrText || pane.previewData.htmlSource || "");
                        }
                        return pane.previewData.kind === "text" ? String(pane.previewData.text || "") : "";
                    }
                    wrapMode: Text.WrapAnywhere
                    color: Theme.on_surface
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }
            }
        }

        Item {
            visible: !pane.showTextBlock && !pane.showOcrBelowImage
            Layout.fillHeight: true
        }

        Rectangle {
            visible: Array.isArray(pane.previewData.meta) && pane.previewData.meta.length > 0
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Theme.outline_variant
        }

        Repeater {
            model: pane.previewData.meta || []
            delegate: RowLayout {
                required property var modelData
                Layout.fillWidth: true
                spacing: 8
                Text {
                    Layout.preferredWidth: 68
                    text: parent.modelData[0]
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }
                Text {
                    Layout.fillWidth: true
                    text: parent.modelData[1]
                    wrapMode: Text.WrapAnywhere
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    color: Theme.on_surface
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }
            }
        }

        // Compact secondary keyboard hint strip
        Text {
            visible: pane.showShortcuts
            Layout.fillWidth: true
            text: "↵ Open · ^E nvim · ^C Path · ^Y Snippet"
            elide: Text.ElideRight
            font.family: Theme.fontFamily
            font.pixelSize: Math.max(8, Math.round(9 * Config.fontScale))
            color: Theme.on_surface_variant
        }
    }
}
