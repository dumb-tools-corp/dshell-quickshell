import QtQuick
import QtQuick.Layouts
import ".."

// Base UI Pending Review Banner for newly registered or updated external widgets.
BaseCard {
    id: banner

    variant: "outlined"
    padding: Theme.spaceMNudge
    spacing: Theme.spaceS
    color: Theme.alpha(Theme.warning, 0.12)
    border.width: Theme.strokeThin
    border.color: Theme.alpha(Theme.warning, 0.55)

    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.spaceS

        BaseIcon {
            icon: "triangle-alert"
            filled: true
            size: Theme.sf(16)
            color: Theme.warning
        }
        Text {
            Layout.fillWidth: true
            text: WidgetRegistry.pendingWidgets.length === 1
                ? "1 widget waiting for permission approval"
                : (WidgetRegistry.pendingWidgets.length + " widgets waiting for permission approval")
            color: Theme.fg1
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeCaption1
            font.weight: Font.DemiBold
        }
    }

    Repeater {
        model: WidgetRegistry.pendingWidgets
        delegate: RowLayout {
            id: pendItem
            required property var modelData
            Layout.fillWidth: true
            spacing: Theme.spaceS

            BaseIcon {
                icon: pendItem.modelData.icon || "layout-grid"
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
                    color: Theme.fg1
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeCaption1
                    font.weight: Font.DemiBold
                }
                Text {
                    Layout.fillWidth: true
                    text: pendItem.modelData.desc || Config.tildePath(pendItem.modelData.path)
                    elide: Text.ElideRight
                    color: Theme.fg3
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeCaption2
                }
            }

            BaseButton {
                variant: "primary"
                size: "xs"
                label: "Review"
                accessibleName: "Review permissions for " + pendItem.modelData.name
                onClicked: WidgetRegistry.requestReview(pendItem.modelData.id)
            }
        }
    }
}
