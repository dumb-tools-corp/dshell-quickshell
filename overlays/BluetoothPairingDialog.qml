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

    readonly property var targetScreen: ShellState.focusedScreen

    Connections {
        target: ShellState
        function onScreenLockedChanged() {
            if (ShellState.screenLocked) BluetoothPower.rejectAllPairing();
        }
    }

    LazyLoader {
        active: !ShellState.screenLocked && BluetoothPower.pairingRequest !== null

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
            // Short arming guard prevents a stray keypress from accidentally confirming
            // an unsolicited nearby Bluetooth pairing/authorization request.
            property bool acceptArmed: isInputMode

            Timer {
                id: armTimer
                interval: 450
                repeat: false
                onTriggered: win.acceptArmed = true
            }

            readonly property string formattedPasskey: {
                const p = passkeyStr.trim();
                if (p.length === 6) return p.slice(0, 3) + " " + p.slice(3);
                return p;
            }

            readonly property bool canAccept: {
                if (isDisplay) return false;
                if (isInputMode) return body.codeText.trim().length > 0;
                return win.acceptArmed;
            }

            function accept() {
                if (!win.req || win.isDisplay || !win.canAccept) return;
                if (win.isInputMode) {
                    const val = body.codeText.trim();
                    if (val.length === 0) return;
                    body.clearInput();
                    BluetoothPower.respondPairing(true, val);
                } else {
                    BluetoothPower.respondPairing(true, "");
                }
            }

            function reject() {
                body.clearInput();
                BluetoothPower.cancelPairing();
            }

            onReqChanged: {
                if (win.req && win.isInputMode) {
                    armTimer.stop();
                    win.acceptArmed = true;
                    body.clearInput();
                    Qt.callLater(() => body.focusInput());
                } else if (win.req) {
                    win.acceptArmed = false;
                    armTimer.restart();
                    Qt.callLater(() => rejectBtn.forceActiveFocus());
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
                    if (!win.isInputMode) {
                        win.acceptArmed = false;
                        armTimer.restart();
                    }
                    Qt.callLater(() => {
                        if (win.isInputMode) body.focusInput();
                        else rejectBtn.forceActiveFocus();
                    });
                }

                Keys.onEscapePressed: (ev) => {
                    win.reject();
                    ev.accepted = true;
                }
                Keys.onReturnPressed: (ev) => {
                    if (win.isInputMode && win.canAccept) win.accept();
                    ev.accepted = true;
                }
                Keys.onEnterPressed: (ev) => {
                    if (win.isInputMode && win.canAccept) win.accept();
                    ev.accepted = true;
                }

                Rectangle {
                    anchors.fill: parent
                    color: Qt.rgba(0, 0, 0, 0.56)

                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            if (win.isInputMode) body.focusInput();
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
                                        text: Theme.icon("󰂯")
                                        font.family: Theme.iconFontFor("󰂯")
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

                            BluetoothPairingBody {
                                id: body
                                Layout.fillWidth: true
                                isConfirm: win.isConfirm
                                isPin: win.isPin
                                isPasskeyInput: win.isPasskeyInput
                                isInputMode: win.isInputMode
                                isDisplay: win.isDisplay
                                isAuthorize: win.isAuthorize
                                deviceName: win.deviceName
                                passkeyStr: win.passkeyStr
                                formattedPasskey: win.formattedPasskey
                                enteredCount: win.enteredCount
                                serviceUuid: win.serviceUuid
                                canAccept: win.canAccept
                                tabTarget: rejectBtn
                                backtabTarget: win.isDisplay ? rejectBtn : acceptBtn
                                onAcceptRequested: win.accept()
                                onRejectRequested: win.reject()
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
                                    KeyNavigation.tab: win.isDisplay ? (win.isInputMode ? body.codeInputItem : rejectBtn) : acceptBtn
                                    KeyNavigation.backtab: win.isInputMode ? body.codeInputItem : (win.isDisplay ? rejectBtn : acceptBtn)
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
                                    KeyNavigation.tab: win.isInputMode ? body.codeInputItem : rejectBtn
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
