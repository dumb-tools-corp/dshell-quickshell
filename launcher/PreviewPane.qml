import QtQuick
import QtQuick.Layouts
import ".."

// Modular preview pane for Launcher results:
// - Image / PDF / Note / Rendered HTML page preview (`kind === "image"` or `kind === "html"` with thumbnail) + optional OCR excerpt
// - Scrollable text / web / snippet preview (`kind === "text"`)
// - Metadata info table + compact secondary shortcut hints
Rectangle {
    id: pane

    property var previewData: ({ kind: "none", key: "" })
    property bool showShortcuts: true

    readonly property bool isHtml: pane.previewData.kind === "html"
    readonly property bool htmlHasThumb: isHtml && !!pane.previewData.source && String(pane.previewData.source).length > 0
    readonly property bool showImageBlock: pane.previewData.kind === "image" || htmlHasThumb
    readonly property bool showTextBlock: pane.previewData.kind === "text"
    readonly property bool showOcrBelowImage: pane.previewData.kind === "image"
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
                    text: pane.previewData.kind === "text" ? String(pane.previewData.text || "") : ""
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
