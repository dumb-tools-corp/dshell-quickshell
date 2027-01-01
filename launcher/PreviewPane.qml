import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."

// Modular Base UI preview pane for Launcher results:
// - Image / PDF / Note / Rendered HTML page preview (`kind === "image"` or `kind === "html"` with thumbnail) + optional OCR excerpt
// - Scrollable text / web / snippet preview (`kind === "text"`)
// - Metadata info table + compact secondary shortcut hints
Rectangle {
    id: pane

    property var previewData: ({ kind: "none", key: "" })
    property bool showShortcuts: true
    readonly property string previewKey: String(pane.previewData && pane.previewData.key ? pane.previewData.key : "")

    readonly property bool isHtml: pane.previewData.kind === "html"
    readonly property bool htmlHasThumb: isHtml && !!pane.previewData.source && String(pane.previewData.source).length > 0
    readonly property bool showLinkBlock: pane.previewData.kind === "link"
    readonly property bool showImageBlock: pane.previewData.kind === "image" || htmlHasThumb
    readonly property bool showTextBlock: pane.previewData.kind === "text"
    readonly property bool showOcrBelowImage: pane.previewData.kind === "image"
        && !!pane.previewData.ocrText && String(pane.previewData.ocrText).length > 0

    color: "transparent"

    onPreviewKeyChanged: {
        // Clearing the selection while switching to a grid mode should not replay
        // the enter animation on the (possibly collapsed) preview pane.
        if (pane.previewKey.length > 0 && !Config.reducedMotion) contentEnter.restart();
    }
    Component.onCompleted: if (pane.previewKey.length > 0 && !Config.reducedMotion) contentEnter.restart()

    BaseDivider {
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        vertical: true
    }

    ParallelAnimation {
        id: contentEnter
        NumberAnimation {
            target: previewCol
            property: "opacity"
            from: 0.35
            to: 1.0
            duration: Theme.durationFaster
            easing.type: Theme.easingDecelerate
        }
        NumberAnimation {
            target: previewCol
            property: "contentShift"
            from: 8
            to: 0
            duration: Theme.durationNormal
            easing.type: Theme.easingDecelerate
        }
    }

    ColumnLayout {
        id: previewCol
        anchors.fill: parent
        anchors.margins: Theme.spaceM
        spacing: Theme.spaceS
        property real contentShift: 0
        transform: Translate { x: previewCol.contentShift }

        // ---- Web link preview card (clipboard URLs)
        Rectangle {
            id: linkCard
            visible: pane.showLinkBlock
            Layout.fillWidth: true
            Layout.preferredHeight: linkCol.implicitHeight + 24
            radius: Theme.launcherCardRadius
            color: Theme.cardBg
            border.width: Theme.strokeThin
            border.color: Theme.alpha(Theme.compoundBrandStroke, 0.38)
            clip: true

            ColumnLayout {
                id: linkCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: Theme.spaceM
                spacing: 9

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Theme.spaceMNudge

                    Rectangle {
                        Layout.preferredWidth: 40
                        Layout.preferredHeight: 40
                        Layout.alignment: Qt.AlignTop
                        radius: Theme.launcherControlRadius
                        color: Theme.brandBg2
                        border.width: Theme.strokeThin
                        border.color: Theme.alpha(Theme.compoundBrandStroke, 0.30)

                        Image {
                            id: linkFavicon
                            anchors.centerIn: parent
                            width: 22
                            height: 22
                            source: linkCard.visible ? String(pane.previewData.favicon || "") : ""
                            sourceSize: Qt.size(44, 44)
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            cache: true
                            visible: status === Image.Ready && source.toString().length > 0
                        }
                        BaseIcon {
                            anchors.centerIn: parent
                            visible: !linkFavicon.visible
                            icon: "globe"
                            size: Theme.sf(18)
                            color: Theme.compoundBrandFg
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 2

                        Text {
                            Layout.fillWidth: true
                            text: String(pane.previewData.title || pane.previewData.domain || pane.previewData.url || "")
                            color: Theme.fg1
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeCaption1
                            font.weight: Font.DemiBold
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
                            color: Theme.compoundBrandFg
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeCaption2
                            elide: Text.ElideRight
                            maximumLineCount: 1
                        }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    visible: String(pane.previewData.description || "").length > 0
                    text: String(pane.previewData.description || "")
                    color: Theme.fg2
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeCaption2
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
                    sourceSize.height: 264
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: true
                    clip: true
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: linkUrlRow.implicitHeight + 12
                    radius: Theme.launcherControlRadius
                    color: Theme.bg3
                    border.width: Theme.strokeThin
                    border.color: Theme.stroke2

                    RowLayout {
                        id: linkUrlRow
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: Theme.spaceS
                        anchors.rightMargin: Theme.spaceS
                        spacing: Theme.spaceSNudge

                        BaseIcon {
                            Layout.alignment: Qt.AlignTop
                            icon: "link"
                            size: Theme.sf(12)
                            color: Theme.fg3
                        }
                        Text {
                            Layout.fillWidth: true
                            text: String(pane.previewData.url || "")
                            color: Theme.fg3
                            font.family: Theme.monoFontFamily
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
            radius: Theme.launcherRadius
            color: pane.previewData.isPage ? "#f5f5f7" : Theme.bg2
            border.width: Theme.strokeThin
            border.color: Theme.stroke2
            clip: true
            BaseImage {
                id: previewImg
                anchors.fill: parent
                radius: Theme.launcherRadius
                maskColor: pane.previewData.isPage ? "#f5f5f7" : Theme.bg2
                source: pane.showImageBlock ? String(pane.previewData.source || "") : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: true
                sourceSize.width: 640
                sourceSize.height: 640
            }
            ColumnLayout {
                visible: previewImg.status !== Image.Ready
                anchors.centerIn: parent
                spacing: Theme.spaceSNudge
                BaseIcon {
                    Layout.alignment: Qt.AlignHCenter
                    icon: previewImg.status === Image.Error ? "image-off" : "image"
                    color: pane.previewData.isPage ? "#666670" : Theme.fg3
                    size: Theme.sf(24)
                }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: previewImg.status === Image.Error ? "Preview unavailable" : "Loading preview…"
                    color: pane.previewData.isPage ? "#666670" : Theme.fg3
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeCaption1
                }
            }
        }

        // Optional OCR / readable text excerpt below image or rendered HTML preview
        Rectangle {
            visible: pane.showOcrBelowImage
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: Theme.launcherCardRadius
            color: Theme.bg2
            border.width: Theme.strokeThin
            border.color: Theme.stroke2
            clip: true
            Flickable {
                anchors.fill: parent
                anchors.margins: Theme.spaceS
                contentWidth: width
                contentHeight: ocrTextItem.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                clip: true
                ScrollBar.vertical: BaseScrollBar {}
                Text {
                    id: ocrTextItem
                    width: parent.width
                    text: String(pane.previewData.ocrText || "")
                    wrapMode: Text.Wrap
                    color: Theme.fg1
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeCaption1
                }
            }
        }

        // ---- Scrollable text / HTML source / web / snippet preview
        Rectangle {
            visible: pane.showTextBlock
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: Theme.launcherCardRadius
            color: Theme.bg2
            border.width: Theme.strokeThin
            border.color: Theme.stroke2
            clip: true
            Flickable {
                anchors.fill: parent
                anchors.margins: Theme.spaceMNudge
                contentWidth: width
                contentHeight: bodyText.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                clip: true
                ScrollBar.vertical: BaseScrollBar {}
                Text {
                    id: bodyText
                    width: parent.width
                    text: pane.previewData.kind === "text" ? String(pane.previewData.text || "") : ""
                    wrapMode: Text.WrapAnywhere
                    color: Theme.fg1
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeCaption1
                }
            }
        }

        Item {
            visible: !pane.showTextBlock && !pane.showOcrBelowImage
            Layout.fillHeight: true
        }

        BaseDivider {
            visible: Array.isArray(pane.previewData.meta) && pane.previewData.meta.length > 0
        }

        Repeater {
            model: pane.previewData.meta || []
            delegate: RowLayout {
                required property var modelData
                Layout.fillWidth: true
                spacing: Theme.spaceS
                Text {
                    Layout.preferredWidth: 68
                    text: parent.modelData[0]
                    color: Theme.fg3
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeCaption1
                }
                Text {
                    Layout.fillWidth: true
                    text: parent.modelData[1]
                    wrapMode: Text.WrapAnywhere
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    color: Theme.fg1
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeCaption1
                }
            }
        }

        // Compact secondary keyboard hint strip
        Text {
            visible: pane.showShortcuts
            Layout.fillWidth: true
            text: "↵ Open · ^E nvim · ^C Path · ^Y Snippet"
            elide: Text.ElideRight
            font.family: Theme.monoFontFamily
            font.pixelSize: Theme.sf(9)
            color: Theme.fg3
        }
    }
}
