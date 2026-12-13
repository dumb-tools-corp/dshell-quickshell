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
    property string folderIcon: "󰉋"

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
            radius: Theme.isBrutalist ? 0 : 1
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
                radius: Theme.isBrutalist ? 0 : 1
                color: Qt.rgba(silhouette.glyphOnFolder.r, silhouette.glyphOnFolder.g, silhouette.glyphOnFolder.b, 0.25)
            }

            // Customizable icon glyph embedded on the folder face
            Text {
                anchors.centerIn: parent
                text: silhouette.folderIcon
                color: silhouette.glyphOnFolder
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(20)
            }

            // Subtle shortcut-link indicator in bottom-right corner (non-destructive reference)
            Rectangle {
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 2
                width: 12
                height: 12
                radius: Theme.isBrutalist ? 0 : 2
                color: Qt.rgba(0, 0, 0, 0.35)

                Text {
                    anchors.centerIn: parent
                    text: "↗"
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(8)
                    font.bold: true
                }
            }
        }
    }

    // File / document silhouette (when isFile is true)
    Item {
        anchors.fill: parent
        visible: silhouette.isFile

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
                radius: Theme.isBrutalist ? 0 : 1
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
                radius: Theme.isBrutalist ? 0 : 1
                color: Qt.rgba(silhouette.glyphOnFolder.r, silhouette.glyphOnFolder.g, silhouette.glyphOnFolder.b, 0.28)
            }

            // File glyph
            Text {
                anchors.centerIn: parent
                text: silhouette.folderIcon
                color: silhouette.glyphOnFolder
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(21)
            }

            // Shortcut-link indicator
            Rectangle {
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 2
                width: 12
                height: 12
                radius: Theme.isBrutalist ? 0 : 2
                color: Qt.rgba(0, 0, 0, 0.35)

                Text {
                    anchors.centerIn: parent
                    text: "↗"
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(8)
                    font.bold: true
                }
            }
        }
    }
}
