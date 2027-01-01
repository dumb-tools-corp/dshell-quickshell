import QtQuick
import ".."

// OS-style layered folder silhouette (directories) or document page silhouette (files).
// Always keep Theme.iconMicroRadius on silhouette pieces so desktop folder icons
// never warp into pills.
Item {
    id: silhouette

    property bool isFile: false
    property color accentColor: "#4A90E2"
    property color glyphOnFolder: "#FFFFFF"
    property string folderIcon: "folder"
    readonly property string resolvedFolderIcon: Theme.icon(folderIcon)
    readonly property bool folderIconUsesLucideFont: resolvedFolderIcon !== String(folderIcon || "").trim()
    property string thumbnailUrl: ""
    property string appIconUrl: ""

    readonly property bool hasAppIcon: isFile && appIconImg.status === Image.Ready && appIconUrl.length > 0
    readonly property bool hasThumbnail: isFile && !hasAppIcon && fileThumbImg.status === Image.Ready && thumbnailUrl.length > 0

    width: 60
    height: 50

    // Folder silhouette (when not a file)
    Item {
        anchors.fill: parent
        visible: !silhouette.isFile

        // Back folder tab
        Rectangle {
            x: 2
            y: 2
            width: 24
            height: 11
            radius: Theme.iconMicroRadius
            color: Qt.darker(silhouette.accentColor, 1.32)
        }

        // Back folder plate
        Rectangle {
            x: 2
            y: 8
            width: 56
            height: 38
            radius: Theme.iconMicroRadius
            color: Qt.darker(silhouette.accentColor, 1.25)
        }

        // Subtle inner paper peek line
        Rectangle {
            x: 7
            y: 11
            width: 46
            height: 4
            radius: Theme.windowRounding
            color: Qt.rgba(silhouette.glyphOnFolder.r, silhouette.glyphOnFolder.g, silhouette.glyphOnFolder.b, 0.45)
        }

        // Front folder body
        Rectangle {
            x: 2
            y: 14
            width: 56
            height: 34
            radius: Theme.iconMicroRadius
            color: silhouette.accentColor
            border.width: 1
            border.color: Qt.rgba(silhouette.glyphOnFolder.r, silhouette.glyphOnFolder.g, silhouette.glyphOnFolder.b, 0.22)

            // Top sheen accent
            Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: 1
                height: 2
                radius: Theme.windowRounding
                color: Qt.rgba(silhouette.glyphOnFolder.r, silhouette.glyphOnFolder.g, silhouette.glyphOnFolder.b, 0.25)
            }

            // Customizable icon glyph embedded on the folder face
            Text {
                anchors.centerIn: parent
                text: silhouette.resolvedFolderIcon
                color: silhouette.glyphOnFolder
                font.family: silhouette.folderIconUsesLucideFont ? Theme.iconFontFor(silhouette.folderIcon) : Theme.fontFamily
                font.pixelSize: Theme.sf(20)
            }

            // Subtle shortcut-link indicator in bottom-right corner (non-destructive reference)
            Rectangle {
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 2
                width: 12
                height: 12
                radius: Theme.windowRounding
                color: Qt.rgba(0, 0, 0, 0.35)

                BaseIcon {
                    anchors.centerIn: parent
                    icon: "arrow-up-right"
                    size: Theme.sf(8)
                    color: "#FFFFFF"
                }
            }
        }
    }

    // Parsed .desktop application icon (rendered cleanly without a document card frame)
    Item {
        anchors.fill: parent
        visible: silhouette.isFile && silhouette.appIconUrl.length > 0
        opacity: silhouette.hasAppIcon ? 1.0 : 0.0

        Image {
            id: appIconImg
            anchors.centerIn: parent
            width: 46
            height: 46
            source: silhouette.isFile ? silhouette.appIconUrl : ""
            sourceSize: Qt.size(96, 96)
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            cache: true
            smooth: true
            mipmap: true
        }

        Rectangle {
            anchors.right: appIconImg.right
            anchors.bottom: appIconImg.bottom
            width: 12
            height: 12
            radius: Theme.windowRounding
            color: Qt.rgba(0, 0, 0, 0.55)

            BaseIcon {
                anchors.centerIn: parent
                icon: "arrow-up-right"
                size: Theme.sf(8)
                color: "#FFFFFF"
            }
        }
    }

    // Real file thumbnail preview (images, PDFs, etc.) when available
    Item {
        anchors.fill: parent
        visible: silhouette.isFile && !silhouette.hasAppIcon

        Rectangle {
            id: thumbFrame
            anchors.centerIn: parent
            visible: silhouette.isFile && silhouette.thumbnailUrl.length > 0 && !silhouette.hasAppIcon
            opacity: silhouette.hasThumbnail ? 1.0 : 0.0
            width: Math.max(26, Math.min(parent.width, Math.round(fileThumbImg.paintedWidth) + 2))
            height: Math.max(26, Math.min(parent.height, Math.round(fileThumbImg.paintedHeight) + 2))
            radius: Theme.iconMicroRadius
            color: Theme.surfaceContainer
            border.width: 1
            border.color: Theme.alpha(Theme.outline, 0.75)
            clip: true

            Image {
                id: fileThumbImg
                anchors.centerIn: parent
                width: silhouette.width - 2
                height: silhouette.height - 2
                source: silhouette.isFile ? silhouette.thumbnailUrl : ""
                sourceSize: Qt.size(128, 128)
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                cache: true
                smooth: true
                mipmap: true
            }

            // Subtle shortcut-link indicator in bottom-right corner
            Rectangle {
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 2
                width: 12
                height: 12
                radius: Theme.windowRounding
                color: Qt.rgba(0, 0, 0, 0.55)

                BaseIcon {
                    anchors.centerIn: parent
                    icon: "arrow-up-right"
                    size: Theme.sf(8)
                    color: "#FFFFFF"
                }
            }
        }
    }

    // File / document silhouette fallback (when isFile is true and no app icon or thumbnail is available)
    Item {
        anchors.fill: parent
        visible: silhouette.isFile && !silhouette.hasAppIcon && !silhouette.hasThumbnail

        Rectangle {
            x: 9
            y: 2
            width: 42
            height: 46
            radius: Theme.iconMicroRadius
            color: silhouette.accentColor
            border.width: 1
            border.color: Qt.rgba(silhouette.glyphOnFolder.r, silhouette.glyphOnFolder.g, silhouette.glyphOnFolder.b, 0.25)

            // Folded top-right dog-ear corner accent
            Rectangle {
                anchors.top: parent.top
                anchors.right: parent.right
                width: 11
                height: 11
                radius: Theme.windowRounding
                color: Qt.darker(silhouette.accentColor, 1.32)
            }

            // Top sheen line
            Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: 1
                anchors.rightMargin: 12
                height: 2
                radius: Theme.windowRounding
                color: Qt.rgba(silhouette.glyphOnFolder.r, silhouette.glyphOnFolder.g, silhouette.glyphOnFolder.b, 0.28)
            }

            // File glyph
            Text {
                anchors.centerIn: parent
                text: silhouette.resolvedFolderIcon
                color: silhouette.glyphOnFolder
                font.family: silhouette.folderIconUsesLucideFont ? Theme.iconFontFor(silhouette.folderIcon) : Theme.fontFamily
                font.pixelSize: Theme.sf(21)
            }

            // Shortcut-link indicator
            Rectangle {
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 2
                width: 12
                height: 12
                radius: Theme.windowRounding
                color: Qt.rgba(0, 0, 0, 0.35)

                BaseIcon {
                    anchors.centerIn: parent
                    icon: "arrow-up-right"
                    size: Theme.sf(8)
                    color: "#FFFFFF"
                }
            }
        }
    }
}
