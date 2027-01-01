import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."

// Base UI Modal Dialog.
// Uses Overlay.overlay so dialogs always center in the full window viewport with a
// modal backdrop, even when declared inside scrollable Settings panes.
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
        width: Math.min((Overlay.overlay ? Overlay.overlay.width : 800) - 48, Math.max(320, root.dialogWidth))
        implicitHeight: Math.min((Overlay.overlay ? Overlay.overlay.height : 640) - 64, dialogCol.implicitHeight)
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
            color: Theme.bgOverlay
        }

        enter: Transition {
            ParallelAnimation {
                NumberAnimation {
                    property: "opacity"
                    from: 0.0
                    to: 1.0
                    duration: Theme.durationNormal
                    easing.type: Theme.easingDecelerate
                }
                NumberAnimation {
                    property: "scale"
                    from: 0.94
                    to: 1.0
                    duration: Theme.durationNormal
                    easing.type: Theme.easingDecelerate
                }
            }
        }

        exit: Transition {
            ParallelAnimation {
                NumberAnimation {
                    property: "opacity"
                    from: 1.0
                    to: 0.0
                    duration: Theme.durationNormal
                    easing.type: Theme.easingDecelerate
                }
                NumberAnimation {
                    property: "scale"
                    from: 1.0
                    to: 0.96
                    duration: Theme.durationNormal
                    easing.type: Theme.easingDecelerate
                }
            }
        }

        background: Rectangle {
            radius: Theme.dialogRadius
            color: Theme.bg1
            border.width: Theme.strokeThin
            border.color: Theme.popupBorderColor
            clip: true
        }

        contentItem: ColumnLayout {
            id: dialogCol
            anchors.fill: parent
            spacing: 0

            // Upper OS ContentDialog body (left-aligned title + supporting text + custom content)
            ColumnLayout {
                Layout.fillWidth: true
                Layout.margins: Theme.spaceXL
                spacing: Theme.spaceM

                RowLayout {
                    visible: root.title.length > 0 || root.icon.length > 0
                    Layout.fillWidth: true
                    spacing: Theme.spaceS

                    BaseIcon {
                        visible: root.icon.length > 0
                        Layout.alignment: Qt.AlignVCenter
                        icon: root.icon
                        size: Theme.sf(17)
                        color: root.confirmDanger ? Theme.error : Theme.compoundBrandFg
                    }

                    Text {
                        visible: root.title.length > 0
                        Layout.fillWidth: true
                        text: root.title
                        color: Theme.fg1
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSubtitle2
                        font.weight: Font.DemiBold
                        wrapMode: Text.WordWrap
                    }
                }

                Text {
                    visible: root.supportingText.length > 0
                    Layout.fillWidth: true
                    text: root.supportingText
                    color: Theme.fg2
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeBody1
                    lineHeight: 1.35
                    wrapMode: Text.WordWrap
                }

                ColumnLayout {
                    id: bodySlot
                    visible: children.length > 0
                    Layout.fillWidth: true
                    spacing: Theme.spaceM
                }
            }

            // Hairline divider
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 1
                color: Theme.stroke2
            }

            // Recessed OS ContentDialog footer
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: footerRow.implicitHeight + 24
                color: Theme.bg2

                RowLayout {
                    id: footerRow
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: Theme.spaceXL
                    anchors.rightMargin: Theme.spaceXL
                    spacing: Theme.spaceS

                    Item { Layout.fillWidth: true }

                    BaseButton {
                        visible: root.showCancel && root.cancelLabel.length > 0
                        Layout.minimumWidth: 84
                        variant: "elevated"
                        size: "sm"
                        label: root.cancelLabel
                        onClicked: root.rejected()
                    }

                    BaseButton {
                        visible: root.confirmLabel.length > 0
                        Layout.minimumWidth: 84
                        enabled: root.confirmEnabled
                        variant: root.confirmDanger ? "danger" : "primary"
                        size: "sm"
                        label: root.confirmLabel
                        onClicked: root.accepted()
                    }
                }
            }
        }
    }
}
