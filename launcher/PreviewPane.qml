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
    readonly property bool showLinkBlock: pane.previewData.kind === "link"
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

        // ---- Web link preview card (clipboard URLs)
        Rectangle {
            id: linkCard
            visible: pane.showLinkBlock
            Layout.fillWidth: true
            Layout.preferredHeight: linkCol.implicitHeight + 24
            radius: Theme.cardRadius
            color: Theme.surfaceContainerHigh
            border.width: 1
            border.color: Theme.alpha(Theme.primary, 0.38)
            clip: true

            ColumnLayout {
                id: linkCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 12
                spacing: 9

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Rectangle {
                        Layout.preferredWidth: 40
                        Layout.preferredHeight: 40
                        Layout.alignment: Qt.AlignTop
                        radius: Theme.isBrutalist ? 0 : 10
                        color: Theme.alpha(Theme.primary, 0.14)
                        border.width: 1
                        border.color: Theme.alpha(Theme.primary, 0.30)

                        Image {
                            id: linkFavicon
                            anchors.centerIn: parent
                            width: 22
                            height: 22
                            source: linkCard.visible ? String(pane.previewData.favicon || "") : ""
                            sourceSize: Qt.size(44, 44)
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            cache: false
                            visible: status === Image.Ready && source.toString().length > 0
                        }
                        M3Icon {
                            anchors.centerIn: parent
                            visible: !linkFavicon.visible
                            icon: "language"
                            size: Theme.sf(18)
                            color: Theme.primary
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 2

                        Text {
                            Layout.fillWidth: true
                            text: String(pane.previewData.title || pane.previewData.domain || pane.previewData.url || "")
                            color: Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.bold: true
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }

                        Text {
                            Layout.fillWidth: true
                            text: {
                                const site = String(pane.previewData.siteName || "");
                                const dom = String(pane.previewData.domain || "");
                                return (site.length > 0 && dom.length > 0 && site.toLowerCase() !== dom.toLowerCase())
                                    ? (site + " · " + dom) : (dom || site);
                            }
                            color: Theme.primary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            elide: Text.ElideRight
                            maximumLineCount: 1
                        }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    visible: String(pane.previewData.description || "").length > 0
                    text: String(pane.previewData.description || "")
                    color: Theme.alpha(Theme.foreground, 0.78)
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                    wrapMode: Text.Wrap
                    maximumLineCount: 4
                    elide: Text.ElideRight
                }

                Image {
                    id: linkOgImage
                    Layout.fillWidth: true
                    Layout.preferredHeight: visible ? 132 : 0
                    visible: status === Image.Ready && source.toString().length > 0
                    source: linkCard.visible ? String(pane.previewData.image || "") : ""
                    sourceSize.width: 480
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: false
                    clip: true
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: linkUrlRow.implicitHeight + 12
                    radius: Theme.isBrutalist ? 0 : 6
                    color: Theme.alpha(Theme.background, 0.55)
                    border.width: 1
                    border.color: Theme.outline_variant

                    RowLayout {
                        id: linkUrlRow
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 6

                        M3Icon {
                            Layout.alignment: Qt.AlignTop
                            icon: "link"
                            size: Theme.sf(12)
                            color: Theme.on_surface_variant
                        }
                        Text {
                            Layout.fillWidth: true
                            text: String(pane.previewData.url || "")
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(9)
                            wrapMode: Text.WrapAnywhere
                            maximumLineCount: 3
                            elide: Text.ElideRight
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
