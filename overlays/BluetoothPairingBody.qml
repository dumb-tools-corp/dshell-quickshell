import QtQuick
import QtQuick.Layouts
import ".."

// Mode-specific body sections for BluetoothPairingDialog (description, passkey
// confirmation/display, service UUID badge, and PIN/passkey input).
ColumnLayout {
    id: body

    property bool isConfirm: false
    property bool isPin: false
    property bool isPasskeyInput: false
    property bool isInputMode: false
    property bool isDisplay: false
    property bool isAuthorize: false
    property string deviceName: ""
    property string passkeyStr: ""
    property string formattedPasskey: ""
    property int enteredCount: 0
    property string serviceUuid: ""
    property bool canAccept: false
    property Item tabTarget: null
    property Item backtabTarget: null

    property alias codeInputItem: codeInput
    property alias codeText: codeInput.text

    signal acceptRequested()
    signal rejectRequested()

    function clearInput() {
        codeInput.text = "";
    }

    function focusInput() {
        codeInput.forceActiveFocus();
    }

    spacing: 14

    // Description text
    Text {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.foreground
        text: {
            if (body.isConfirm)
                return "Confirm that the passkey below matches the one shown on " + body.deviceName + ":";
            if (body.isPin)
                return "Enter the PIN code required to pair with " + body.deviceName + ":";
            if (body.isPasskeyInput)
                return "Enter the 6-digit numeric passkey shown on " + body.deviceName + ":";
            if (body.isDisplay)
                return "Type this passkey on " + body.deviceName + ", then press Enter on the device:";
            if (body.isAuthorize)
                return "Allow " + body.deviceName + " to connect and access this Bluetooth service?";
            return "";
        }
    }

    // Confirm Passkey display box
    Rectangle {
        visible: body.isConfirm
        Layout.fillWidth: true
        implicitHeight: 68
        radius: Theme.cardRadius
        color: Theme.cardBg
        border.width: Theme.strokeThin
        border.color: Theme.alpha(Theme.primary, 0.45)

        Text {
            anchors.centerIn: parent
            text: body.formattedPasskey
            font.family: Theme.monoFontFamily
            font.pixelSize: Math.round(32 * Config.fontScale)
            font.bold: true
            font.letterSpacing: 4
            color: Theme.primary
        }
    }

    // Display Passkey (for Bluetooth keyboards) with entered-digit feedback
    Rectangle {
        visible: body.isDisplay
        Layout.fillWidth: true
        implicitHeight: dispCol.implicitHeight + 24
        radius: Theme.cardRadius
        color: Theme.cardBg
        border.width: Theme.strokeThin
        border.color: Theme.alpha(Theme.primary, 0.45)

        ColumnLayout {
            id: dispCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: 12
            spacing: 8

            Row {
                Layout.alignment: Qt.AlignHCenter
                spacing: 8

                Repeater {
                    model: body.passkeyStr.length
                    delegate: Rectangle {
                        id: digitSlot
                        required property int index
                        readonly property bool isTyped: index < body.enteredCount
                        width: 40
                        height: 48
                        radius: Theme.shapeMedium
                        color: isTyped ? Theme.primaryContainer : Theme.surface
                        border.width: 1
                        border.color: isTyped ? Theme.primary : Theme.outline_variant

                        Text {
                            anchors.centerIn: parent
                            text: body.passkeyStr.charAt(digitSlot.index)
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(24 * Config.fontScale)
                            font.bold: true
                            color: digitSlot.isTyped ? Theme.primary : Theme.foreground
                        }
                    }
                }
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: body.enteredCount > 0
                      ? (body.enteredCount + " of " + body.passkeyStr.length + " digits entered")
                      : "Waiting for keyboard input…"
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
                color: Theme.on_surface_variant
            }
        }
    }

    // Service UUID badge for authorize mode
    Rectangle {
        visible: body.isAuthorize && body.serviceUuid.length > 0
        Layout.fillWidth: true
        implicitHeight: uuidCol.implicitHeight + 16
        radius: Theme.cardRadius
        color: Theme.cardBg
        border.width: Theme.strokeThin
        border.color: Theme.stroke2

        ColumnLayout {
            id: uuidCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: 10
            spacing: 2

            Text {
                text: "SERVICE UUID"
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(9, Theme.fontSizeSmall - 2)
                font.bold: true
                color: Theme.on_surface_variant
            }
            Text {
                Layout.fillWidth: true
                text: body.serviceUuid
                elide: Text.ElideMiddle
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.primary
            }
        }
    }

    // Base UI PIN / Passkey input box
    Rectangle {
        visible: body.isInputMode
        Layout.fillWidth: true
        implicitHeight: 40
        radius: Theme.radiusMedium
        color: Theme.bg1
        border.width: Theme.strokeThin
        border.color: codeInputHover.hovered ? Theme.stroke1Hover : Theme.stroke1
        clip: true

        HoverHandler { id: codeInputHover }

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: Theme.strokeThin
            color: codeInputHover.hovered ? Theme.strokeAccessibleHover : Theme.strokeAccessible
        }

        Rectangle {
            id: codeFocusBar
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: Theme.strokeThick
            color: Theme.compoundBrandStroke
            transform: Scale {
                origin.x: codeFocusBar.width * 0.5
                xScale: codeInput.activeFocus ? 1.0 : 0.0
                Behavior on xScale {
                    NumberAnimation {
                        duration: codeInput.activeFocus ? Theme.durationNormal : Theme.durationUltraFast
                        easing.type: codeInput.activeFocus ? Theme.easingDecelerate : Theme.easingAccelerate
                    }
                }
            }
        }

        TextInput {
            id: codeInput
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            anchors.bottomMargin: 2
            verticalAlignment: Text.AlignVCenter
            activeFocusOnTab: true
            KeyNavigation.tab: body.tabTarget
            KeyNavigation.backtab: body.backtabTarget
            selectByMouse: true
            inputMethodHints: body.isPasskeyInput ? Qt.ImhDigitsOnly : Qt.ImhNone
            maximumLength: body.isPasskeyInput ? 6 : 16
            validator: body.isPasskeyInput ? digitsValidator : null
            color: Theme.foreground
            selectionColor: Theme.primary
            selectedTextColor: Theme.on_primary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize
            clip: true
            Accessible.role: Accessible.EditableText
            Accessible.name: body.isPasskeyInput ? "6-digit Bluetooth passkey" : "Bluetooth PIN code"
            onAccepted: if (body.canAccept) body.acceptRequested()
            Keys.onEscapePressed: (ev) => {
                body.rejectRequested();
                ev.accepted = true;
            }

            RegularExpressionValidator {
                id: digitsValidator
                regularExpression: /^[0-9]{0,6}$/
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: codeInput.text.length === 0
                text: body.isPasskeyInput ? "6-digit passkey" : "PIN code"
                color: Theme.on_surface_variant
                font: codeInput.font
            }
        }
    }
}
