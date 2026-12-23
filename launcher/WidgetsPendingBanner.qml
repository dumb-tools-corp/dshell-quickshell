import QtQuick
import QtQuick.Layouts
import ".."

// Material 3 Expressive Pending Review Banner for newly registered or updated external widgets.
M3Card {
    id: banner

    variant: "outlined"
    padding: 10
    spacing: 8
    color: Theme.alpha(Theme.warning, 0.12)
    border.width: 1
    border.color: Theme.alpha(Theme.warning, 0.55)

    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        M3Icon {
            icon: "warning"
            filled: true
            size: Theme.sf(16)
            color: Theme.warning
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

            M3Icon {
                icon: pendItem.modelData.icon || "widgets"
                size: Theme.sf(16)
                color: Theme.warning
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

            M3Button {
                variant: "filled"
                size: "xs"
                label: "Review"
                accessibleName: "Review permissions for " + pendItem.modelData.name
                onClicked: WidgetRegistry.requestReview(pendItem.modelData.id)
            }
        }
    }
}
