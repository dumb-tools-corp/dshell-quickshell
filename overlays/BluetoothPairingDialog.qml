import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import ".."
import "../services"

// Native themed BlueZ pairing agent dialog (confirm passkey, enter PIN/passkey,
// display passkey for Bluetooth keyboards, and authorize service requests).
Scope {
    id: root

    readonly property var targetScreen: {
        const fm = Hyprland.focusedMonitor;
        if (fm) {
            for (let i = 0; i < Quickshell.screens.length; i++)
                if (Quickshell.screens[i].name === fm.name) return Quickshell.screens[i];
        }
        return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null;
    }

    LazyLoader {
        active: BluetoothPower.pairingRequest !== null

        PanelWindow {
            id: win
            screen: root.targetScreen
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-bt-pairing"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            readonly property var req: BluetoothPower.pairingRequest
            readonly property string reqType: req ? String(req.type || "") : ""
            readonly property string deviceName: req ? String(req.device || req.address || "Bluetooth Device") : ""
            readonly property string deviceAddress: req ? String(req.address || "") : ""
            readonly property string passkeyStr: req ? String(req.passkey || "") : ""
            readonly property int enteredCount: req ? Math.max(0, Number(req.entered) || 0) : 0
            readonly property string serviceUuid: req ? String(req.uuid || "") : ""

            readonly property bool isConfirm: reqType === "confirm_passkey"
            readonly property bool isPin: reqType === "request_pin"
            readonly property bool isPasskeyInput: reqType === "request_passkey"
            readonly property bool isInputMode: isPin || isPasskeyInput
            readonly property bool isDisplay: reqType === "display_passkey"
            readonly property bool isAuthorize: reqType === "authorize"

            readonly property string formattedPasskey: {
                const p = passkeyStr.trim();
                if (p.length === 6) return p.slice(0, 3) + " " + p.slice(3);
                return p;
            }

            readonly property bool canAccept: {
                if (isDisplay) return false;
                if (isInputMode) return codeInput.text.trim().length > 0;
                return true;
            }

            function accept() {
                if (!win.req || win.isDisplay) return;
                if (win.isInputMode) {
                    const val = codeInput.text.trim();
                    if (val.length === 0) return;
                    codeInput.text = "";
                    BluetoothPower.respondPairing(true, val);
                } else {
                    BluetoothPower.respondPairing(true, "");
                }
            }

            function reject() {
                codeInput.text = "";
                BluetoothPower.cancelPairing();
            }

            onReqChanged: {
                if (win.req && win.isInputMode) {
                    codeInput.text = "";
                    Qt.callLater(() => codeInput.forceActiveFocus());
                } else if (win.req) {
                    Qt.callLater(() => keyRoot.forceActiveFocus());
                }
            }

            FocusScope {
                id: keyRoot
                anchors.fill: parent
                focus: true
                opacity: 0

                ParallelAnimation {
                    id: enterAnim
                    NumberAnimation { target: keyRoot; property: "opacity"; from: 0; to: 1; duration: 150; easing.type: Easing.OutCubic }
                    NumberAnimation { target: card; property: "scale"; from: 0.96; to: 1.0; duration: 170; easing.type: Easing.OutCubic }
                }

                Component.onCompleted: {
                    enterAnim.start();
                    Qt.callLater(() => {
                        if (win.isInputMode) codeInput.forceActiveFocus();
                        else if (!win.isDisplay) acceptBtn.forceActiveFocus();
                        else rejectBtn.forceActiveFocus();
                    });
                }

                Keys.onEscapePressed: (ev) => {
                    win.reject();
                    ev.accepted = true;
                }
                Keys.onReturnPressed: (ev) => {
                    if (win.canAccept) win.accept();
                    ev.accepted = true;
                }
                Keys.onEnterPressed: (ev) => {
                    if (win.canAccept) win.accept();
                    ev.accepted = true;
                }

                Rectangle {
                    anchors.fill: parent
                    color: Qt.rgba(0, 0, 0, 0.56)

                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            if (win.isInputMode) codeInput.forceActiveFocus();
                            else keyRoot.forceActiveFocus();
                        }
                    }

                    Rectangle {
                        id: card
                        anchors.centerIn: parent
                        scale: 0.96
                        width: Math.min(416, (win.screen ? win.screen.width - 32 : 416))
                        implicitHeight: cardCol.implicitHeight + 36
                        height: implicitHeight
                        radius: Config.cornerRadius
                        color: Theme.surface
                        border.width: 1
                        border.color: Theme.popupBorderColor

                        ColumnLayout {
                            id: cardCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 18
                            spacing: 14

                            // Header
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 12

                                Rectangle {
                                    Layout.preferredWidth: 42
                                    Layout.preferredHeight: 42
                                    radius: Config.cornerRadius
                                    color: Theme.alpha(Theme.primary, 0.16)
                                    border.width: 1
                                    border.color: Theme.alpha(Theme.primary, 0.45)

                                    Text {
                                        anchors.centerIn: parent
                                        text: "󰂯"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Math.round(20 * Config.fontScale)
                                        color: Theme.primary
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2

                                    Text {
                                        Layout.fillWidth: true
                                        text: {
                                            if (win.isConfirm) return "Bluetooth Pairing Request";
                                            if (win.isPin) return "Enter Bluetooth PIN";
                                            if (win.isPasskeyInput) return "Enter Bluetooth Passkey";
                                            if (win.isDisplay) return "Pair Bluetooth Keyboard";
                                            if (win.isAuthorize) return "Authorize Bluetooth Service";
                                            return "Bluetooth Pairing";
                                        }
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeLarge
                                        font.bold: true
                                        color: Theme.foreground
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        visible: text.length > 0
                                        text: {
                                            const parts = [];
                                            if (win.deviceName.length > 0) parts.push(win.deviceName);
                                            if (win.deviceAddress.length > 0 && win.deviceAddress !== win.deviceName)
                                                parts.push(win.deviceAddress);
                                            return parts.join("  ·  ");
                                        }
                                        elide: Text.ElideMiddle
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Math.max(9, Theme.fontSizeSmall - 2)
                                        color: Theme.on_surface_variant
                                    }
                                }
                            }

                            // Description text
                            Text {
                                Layout.fillWidth: true
                                wrapMode: Text.Wrap
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                color: Theme.foreground
                                text: {
                                    if (win.isConfirm)
                                        return "Confirm that the passkey below matches the one shown on " + win.deviceName + ":";
                                    if (win.isPin)
                                        return "Enter the PIN code required to pair with " + win.deviceName + ":";
                                    if (win.isPasskeyInput)
                                        return "Enter the 6-digit numeric passkey shown on " + win.deviceName + ":";
                                    if (win.isDisplay)
                                        return "Type this passkey on " + win.deviceName + ", then press Enter on the device:";
                                    if (win.isAuthorize)
                                        return "Allow " + win.deviceName + " to connect and access this Bluetooth service?";
                                    return "";
                                }
                            }

                            // Confirm Passkey display box
                            Rectangle {
                                visible: win.isConfirm
                                Layout.fillWidth: true
                                implicitHeight: 68
                                radius: Config.cornerRadius
                                color: Theme.surface_variant
                                border.width: 1
                                border.color: Theme.alpha(Theme.primary, 0.45)

                                Text {
                                    anchors.centerIn: parent
                                    text: win.formattedPasskey
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Math.round(32 * Config.fontScale)
                                    font.bold: true
                                    font.letterSpacing: 4
                                    color: Theme.primary
                                }
                            }

                            // Display Passkey (for Bluetooth keyboards) with entered-digit feedback
                            Rectangle {
                                visible: win.isDisplay
                                Layout.fillWidth: true
                                implicitHeight: dispCol.implicitHeight + 24
                                radius: Config.cornerRadius
                                color: Theme.surface_variant
                                border.width: 1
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
                                            model: win.passkeyStr.length
                                            delegate: Rectangle {
                                                id: digitSlot
                                                required property int index
                                                readonly property bool isTyped: index < win.enteredCount
                                                width: 40
                                                height: 48
                                                radius: Config.cornerRadius
                                                color: isTyped ? Theme.alpha(Theme.primary, 0.22) : Theme.surface
                                                border.width: 1
                                                border.color: isTyped ? Theme.primary : Theme.outline_variant

                                                Text {
                                                    anchors.centerIn: parent
                                                    text: win.passkeyStr.charAt(digitSlot.index)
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
                                        text: win.enteredCount > 0
                                              ? (win.enteredCount + " of " + win.passkeyStr.length + " digits entered")
                                              : "Waiting for keyboard input…"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
                                        color: Theme.on_surface_variant
                                    }
                                }
                            }

                            // Service UUID badge for authorize mode
                            Rectangle {
                                visible: win.isAuthorize && win.serviceUuid.length > 0
                                Layout.fillWidth: true
                                implicitHeight: uuidCol.implicitHeight + 16
                                radius: Config.cornerRadius
                                color: Theme.surface_variant
                                border.width: 1
                                border.color: Theme.outline_variant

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
                                        text: win.serviceUuid
                                        elide: Text.ElideMiddle
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSmall
                                        color: Theme.primary
                                    }
                                }
                            }

                            // PIN / Passkey input box
                            Rectangle {
                                visible: win.isInputMode
                                Layout.fillWidth: true
                                implicitHeight: 40
                                radius: Config.cornerRadius
                                color: Theme.surface_variant
                                border.width: 1
                                border.color: codeInput.activeFocus ? Theme.primary : Theme.outline_variant
                                clip: true

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    height: 2
                                    color: Theme.primary
                                }

                                TextInput {
                                    id: codeInput
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    anchors.bottomMargin: 2
                                    verticalAlignment: Text.AlignVCenter
                                    activeFocusOnTab: true
                                    KeyNavigation.tab: rejectBtn
                                    KeyNavigation.backtab: win.isDisplay ? rejectBtn : acceptBtn
                                    selectByMouse: true
                                    inputMethodHints: win.isPasskeyInput ? Qt.ImhDigitsOnly : Qt.ImhNone
                                    maximumLength: win.isPasskeyInput ? 6 : 16
                                    validator: win.isPasskeyInput ? digitsValidator : null
                                    color: Theme.foreground
                                    selectionColor: Theme.primary
                                    selectedTextColor: Theme.on_primary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSize
                                    clip: true
                                    Accessible.role: Accessible.EditableText
                                    Accessible.name: win.isPasskeyInput ? "6-digit Bluetooth passkey" : "Bluetooth PIN code"
                                    onAccepted: if (win.canAccept) win.accept()
                                    Keys.onEscapePressed: (ev) => {
                                        win.reject();
                                        ev.accepted = true;
                                    }

                                    RegularExpressionValidator {
                                        id: digitsValidator
                                        regularExpression: /^[0-9]{0,6}$/
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: codeInput.text.length === 0
                                        text: win.isPasskeyInput ? "6-digit passkey" : "PIN code"
                                        color: Theme.on_surface_variant
                                        font: codeInput.font
                                    }
                                }
                            }

                            // Action buttons
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Item { Layout.fillWidth: true }

                                Rectangle {
                                    id: rejectBtn
                                    implicitWidth: Math.max(92, rejLbl.implicitWidth + 24)
                                    implicitHeight: 32
                                    radius: Config.cornerRadius
                                    activeFocusOnTab: true
                                    KeyNavigation.tab: win.isDisplay ? (win.isInputMode ? codeInput : rejectBtn) : acceptBtn
                                    KeyNavigation.backtab: win.isInputMode ? codeInput : (win.isDisplay ? rejectBtn : acceptBtn)
                                    color: (rM.containsMouse || activeFocus) ? Theme.surface_variant : "transparent"
                                    border.width: activeFocus ? 2 : 1
                                    border.color: activeFocus ? Theme.primary : Theme.outline_variant
                                    Accessible.role: Accessible.Button
                                    Accessible.name: rejLbl.text
                                    Keys.onReturnPressed: win.reject()
                                    Keys.onEnterPressed: win.reject()
                                    Keys.onSpacePressed: win.reject()

                                    Text {
                                        id: rejLbl
                                        anchors.centerIn: parent
                                        text: {
                                            if (win.isConfirm) return "Reject";
                                            if (win.isAuthorize) return "Deny";
                                            return "Cancel";
                                        }
                                        color: Theme.foreground
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSmall
                                    }

                                    MouseArea {
                                        id: rM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: win.reject()
                                    }
                                }

                                Rectangle {
                                    id: acceptBtn
                                    visible: !win.isDisplay
                                    implicitWidth: Math.max(108, accLbl.implicitWidth + 28)
                                    implicitHeight: 32
                                    radius: Config.cornerRadius
                                    activeFocusOnTab: true
                                    KeyNavigation.tab: win.isInputMode ? codeInput : rejectBtn
                                    KeyNavigation.backtab: rejectBtn
                                    opacity: win.canAccept ? 1.0 : 0.55
                                    color: (aM.containsMouse || activeFocus) ? Qt.lighter(Theme.primary, 1.1) : Theme.primary
                                    border.width: activeFocus ? 2 : 0
                                    border.color: Theme.foreground
                                    Accessible.role: Accessible.Button
                                    Accessible.name: accLbl.text
                                    Keys.onReturnPressed: if (win.canAccept) win.accept()
                                    Keys.onEnterPressed: if (win.canAccept) win.accept()
                                    Keys.onSpacePressed: if (win.canAccept) win.accept()

                                    Text {
                                        id: accLbl
                                        anchors.centerIn: parent
                                        text: {
                                            if (win.isConfirm) return "Confirm & Pair";
                                            if (win.isAuthorize) return "Allow";
                                            return "Pair";
                                        }
                                        color: Theme.on_primary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSmall
                                        font.bold: true
                                    }

                                    MouseArea {
                                        id: aM
                                        anchors.fill: parent
                                        enabled: win.canAccept
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: win.accept()
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
