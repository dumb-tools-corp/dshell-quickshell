import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."

// Material 3 Expressive Basic Dialog (https://m3.material.io/components/dialogs/overview)
// Uses Overlay.overlay so dialogs always center in the full window viewport with a
// proper modal scrim backdrop, even when declared inside scrollable Settings panes.
Item {
    id: root

    property bool open: false
    property string icon: ""
    property string title: ""
    property string supportingText: ""
    property string confirmLabel: "Confirm"
    property string cancelLabel: "Cancel"
    property bool confirmDanger: false
    property bool confirmEnabled: true
    property bool showCancel: true
    property bool dismissOnBackdrop: true
    property int dialogWidth: 420
    default property alias bodyContent: bodySlot.data

    signal accepted()
    signal rejected()

    width: 0
    height: 0
    visible: false

    onOpenChanged: {
        if (open) {
            if (!dlgPopup.visible) dlgPopup.open();
        } else {
            if (dlgPopup.visible) dlgPopup.close();
        }
    }

    Popup {
        id: dlgPopup
        parent: Overlay.overlay
        anchors.centerIn: Overlay.overlay
        width: Math.min((Overlay.overlay ? Overlay.overlay.width : 800) - 48, Math.max(300, root.dialogWidth))
        implicitHeight: Math.min((Overlay.overlay ? Overlay.overlay.height : 640) - 64, dialogCol.implicitHeight + 48)
        padding: 0
        modal: true
        focus: true
        closePolicy: root.dismissOnBackdrop
            ? (Popup.CloseOnEscape | Popup.CloseOnPressOutside)
            : Popup.CloseOnEscape

        onClosed: {
            if (root.open) root.rejected();
        }

        Overlay.modal: Rectangle {
            color: Qt.rgba(0, 0, 0, 0.52)
        }

        enter: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; from: 0.0; to: 1.0; duration: Theme.motionFastEffectsDuration; easing.type: Easing.OutCubic }
                NumberAnimation { property: "scale"; from: 0.92; to: 1.0; duration: Theme.motionDefaultSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionFastOvershoot }
            }
        }

        exit: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; from: 1.0; to: 0.0; duration: Theme.motionFastEffectsDuration; easing.type: Easing.OutCubic }
                NumberAnimation { property: "scale"; from: 1.0; to: 0.95; duration: Theme.motionFastEffectsDuration; easing.type: Easing.OutCubic }
            }
        }

        background: Rectangle {
            radius: 0
            color: Theme.surfaceContainerHigh
            border.width: 1.5
            border.color: Theme.outline
        }

        contentItem: ColumnLayout {
            id: dialogCol
            anchors.fill: parent
            anchors.margins: 24
            spacing: 16

            // Optional M3 Hero Icon
            M3Icon {
                visible: root.icon.length > 0
                Layout.alignment: Qt.AlignHCenter
                icon: root.icon
                size: Theme.sf(24)
                filled: true
                color: root.confirmDanger ? Theme.error : Theme.secondary
            }

            // HeadlineSmall Title
            Text {
                visible: root.title.length > 0
                Layout.fillWidth: true
                horizontalAlignment: root.icon.length > 0 ? Text.AlignHCenter : Text.AlignLeft
                text: root.title
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(18)
                font.weight: Font.Medium
                wrapMode: Text.WordWrap
            }

            // BodyMedium Supporting Text
            Text {
                visible: root.supportingText.length > 0
                Layout.fillWidth: true
                text: root.supportingText
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                lineHeight: 1.35
                wrapMode: Text.WordWrap
            }

            // Custom body content slot
            ColumnLayout {
                id: bodySlot
                visible: children.length > 0
                Layout.fillWidth: true
                spacing: 12
            }

            // Right-aligned M3 Dialog Actions
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 4
                spacing: 8

                Item { Layout.fillWidth: true }

                M3Button {
                    visible: root.showCancel && root.cancelLabel.length > 0
                    variant: "text"
                    size: "md"
                    label: root.cancelLabel
                    onClicked: root.rejected()
                }

                M3Button {
                    visible: root.confirmLabel.length > 0
                    enabled: root.confirmEnabled
                    variant: root.confirmDanger ? "danger" : "filled"
                    size: "md"
                    label: root.confirmLabel
                    onClicked: root.accepted()
                }
            }
        }
    }
}
