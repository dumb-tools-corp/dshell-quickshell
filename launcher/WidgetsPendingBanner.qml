import QtQuick
import QtQuick.Layouts
import ".."

// Pending Review Banner for newly registered or updated external widgets.
Rectangle {
    id: banner

    Layout.fillWidth: true
    implicitHeight: pendCol.implicitHeight + 16
    radius: Config.cornerRadius
    color: Theme.alpha(Theme.warning, 0.12)
    border.width: 1
    border.color: Theme.alpha(Theme.warning, 0.55)

    ColumnLayout {
        id: pendCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 8
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Text {
                text: Theme.icon("󰀪")
                color: Theme.warning
                font.family: Theme.iconFontFor("󰀪")
                font.pixelSize: Theme.fontSize
            }
            Text {
                Layout.fillWidth: true
                text: WidgetRegistry.pendingWidgets.length === 1
                    ? "1 widget waiting for permission approval"
                    : (WidgetRegistry.pendingWidgets.length + " widgets waiting for permission approval")
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
            }
        }

        Repeater {
            model: WidgetRegistry.pendingWidgets
            delegate: RowLayout {
                id: pendItem
                required property var modelData
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: Theme.icon(pendItem.modelData.icon || "󰕮")
                    color: Theme.warning
                    font.family: Theme.iconFontFor(pendItem.modelData.icon || "󰕮")
                    font.pixelSize: Theme.fontSize
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1
                    Text {
                        Layout.fillWidth: true
                        text: pendItem.modelData.name + (pendItem.modelData.status === "needs_review" ? " · Updated permissions" : " · New")
                        elide: Text.ElideRight
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.bold: true
                    }
                    Text {
                        Layout.fillWidth: true
                        text: pendItem.modelData.desc || Config.tildePath(pendItem.modelData.path)
                        elide: Text.ElideRight
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                    }
                }

                Rectangle {
                    implicitWidth: 68
                    implicitHeight: 24
                    radius: Config.cornerRadius
                    color: revM.containsMouse ? Qt.lighter(Theme.warning, 1.08) : Theme.warning
                    Accessible.role: Accessible.Button
                    Accessible.name: "Review permissions for " + pendItem.modelData.name

                    Text {
                        anchors.centerIn: parent
                        text: "Review"
                        color: Theme.on_warning
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        font.bold: true
                    }
                    MouseArea {
                        id: revM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: WidgetRegistry.requestReview(pendItem.modelData.id)
                    }
                }
            }
        }
    }
}
