import QtQuick
import QtQuick.Layouts

// Stage 2 Sign-In panel for SDDM quickshell-lock theme:
// Brutalist square avatar (click to cycle users), display name, bottom-accent
// password box with peek & submit buttons, shake feedback, and Caps/Num/status badges.
Item {
    id: signInLayer

    property bool signInOpen: false
    property bool powerMenuOpen: false
    property bool sessionMenuOpen: false
    property int sessionsCount: 0
    property bool allowPowerActions: true
    property string avatarUrl: ""
    property string syncedAvatarUrl: ""
    property bool _avatarUseFallback: false
    onAvatarUrlChanged: _avatarUseFallback = false
    property string displayName: "User"
    property int usersCount: 1

    property string passwordText: ""
    property bool showPassword: false
    property bool authenticating: false
    property string statusMessage: ""
    property bool statusIsError: false
    property bool capsLockOn: false
    property bool numLockOn: false
    property int shakeNonce: 0

    property string fontFamily: "JetBrainsMono Nerd Font"
    property string iconFontFamily: fontFamily
    property bool hasLucide: false
    property real fontScale: 1.0
    property int fontSize: 13
    property int fontSizeSmall: 11
    property int cornerRadius: 0

    property color cSurface: "#0a0a0a"
    property color cForeground: "#ededed"
    property color cOnSurfaceVariant: "#a1a1aa"
    property color cPrimary: "#458e3b"
    property color cOnPrimary: "#fafafa"
    property color cOutline: "#52525b"
    property color cError: "#eb413a"
    property color cWarning: "#f2a420"
    property color popupBorderColor: Qt.rgba(1, 1, 1, 0.16)

    signal backdropClicked()
    signal cycleUserRequested()
    signal passwordEdited(string value)
    signal submitRequested()
    signal showPasswordRequested(bool show)
    signal openSessionMenuRequested()
    signal openPowerMenuRequested()
    signal escapePressed()
    signal refreshLedsRequested()
    signal userActivity()

    function alpha(c, a) {
        const col = Qt.color(c);
        return Qt.rgba(col.r, col.g, col.b, a);
    }

    function focusInput() {
        passInput.forceActiveFocus();
    }

    onShakeNonceChanged: {
        shakeAnim.restart();
        passInput.forceActiveFocus();
    }

    onPasswordTextChanged: {
        if (passInput.text !== signInLayer.passwordText) {
            passInput.text = signInLayer.passwordText;
            passInput.cursorPosition = passInput.text.length;
        }
    }

    opacity: signInOpen ? 1.0 : 0.0
    scale: signInOpen ? 1.0 : 0.96
    visible: opacity > 0.01

    Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

    MouseArea {
        anchors.fill: parent
        onClicked: {
            signInLayer.backdropClicked();
            passInput.forceActiveFocus();
        }
    }

    Column {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -18
        spacing: 16
        width: 320

        // Brutalist sharp framed avatar (matches LockScreenSignIn.qml)
        Rectangle {
            id: avatarWrap
            anchors.horizontalCenter: parent.horizontalCenter
            width: 116
            height: 116
            radius: 0
            color: signInLayer.alpha(signInLayer.cSurface, 0.78)
            border.width: 2
            border.color: signInLayer.cPrimary
            clip: true
            scale: (signInLayer.usersCount > 1 && avatarMouse.containsMouse) ? 1.03 : 1.0
            Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

            Image {
                id: avatarImg
                anchors.fill: parent
                source: signInLayer._avatarUseFallback ? signInLayer.syncedAvatarUrl : signInLayer.avatarUrl
                sourceSize: Qt.size(128, 128)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
                smooth: true
                visible: status === Image.Ready
                onStatusChanged: {
                    if (status === Image.Error && !signInLayer._avatarUseFallback
                            && String(signInLayer.avatarUrl) !== String(signInLayer.syncedAvatarUrl)
                            && signInLayer.syncedAvatarUrl.length > 0) {
                        signInLayer._avatarUseFallback = true;
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                visible: avatarImg.status !== Image.Ready
                text: signInLayer.hasLucide ? "\ue468" : "󰀄"
                font.family: signInLayer.iconFontFamily
                font.pixelSize: Math.round(58 * signInLayer.fontScale)
                color: signInLayer.alpha(signInLayer.cForeground, 0.85)
            }

            MouseArea {
                id: avatarMouse
                anchors.fill: parent
                hoverEnabled: true
                enabled: signInLayer.usersCount > 1
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: {
                    signInLayer.cycleUserRequested();
                    passInput.forceActiveFocus();
                }
            }
        }

        // Display Name
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: signInLayer.displayName
            font.family: signInLayer.fontFamily
            font.pixelSize: Math.round(28 * signInLayer.fontScale)
            font.weight: Font.DemiBold
            color: "#ffffff"
            style: Text.Raised
            styleColor: Qt.rgba(0, 0, 0, 0.45)
        }

        Item { width: 1; height: 4 }

        // Fluent Password Input Box (bottom accent bar + peek + submit)
        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 304
            height: 42

            Rectangle {
                id: inputBox
                width: parent.width
                height: parent.height
                x: 0
                radius: signInLayer.cornerRadius
                color: signInLayer.alpha(signInLayer.cSurface, passInput.activeFocus ? 0.92 : 0.84)
                border.width: 1
                border.color: signInLayer.statusIsError
                    ? signInLayer.alpha(signInLayer.cError, 0.75)
                    : (passInput.activeFocus ? signInLayer.alpha(signInLayer.cPrimary, 0.85) : signInLayer.popupBorderColor)
                clip: true
                Behavior on color { ColorAnimation { duration: 100 } }
                Behavior on border.color { ColorAnimation { duration: 100 } }

                SequentialAnimation {
                    id: shakeAnim
                    NumberAnimation { target: inputBox; property: "x"; to: -10; duration: 45; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: inputBox; property: "x"; to: 10;  duration: 60; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: inputBox; property: "x"; to: -7;  duration: 55; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: inputBox; property: "x"; to: 5;   duration: 50; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: inputBox; property: "x"; to: 0;   duration: 45; easing.type: Easing.OutQuad }
                }

                // Fluent bottom accent line
                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 2
                    color: signInLayer.statusIsError ? signInLayer.cError
                         : (passInput.activeFocus ? signInLayer.cPrimary : signInLayer.cOutline)
                    Behavior on color { ColorAnimation { duration: 120 } }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 4
                    anchors.bottomMargin: 2
                    spacing: 4

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.right: parent.right
                            visible: passInput.text.length === 0
                            text: signInLayer.authenticating ? "Signing in…" : "Password"
                            font.family: signInLayer.fontFamily
                            font.pixelSize: signInLayer.fontSize
                            color: signInLayer.cOnSurfaceVariant
                            elide: Text.ElideRight
                        }

                        TextInput {
                            id: passInput
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            focus: signInLayer.signInOpen && !signInLayer.powerMenuOpen && !signInLayer.sessionMenuOpen
                            enabled: !signInLayer.authenticating
                            echoMode: signInLayer.showPassword ? TextInput.Normal : TextInput.Password
                            passwordCharacter: "•"
                            passwordMaskDelay: 0
                            color: signInLayer.cForeground
                            selectionColor: signInLayer.cPrimary
                            selectedTextColor: signInLayer.cOnPrimary
                            font.family: signInLayer.fontFamily
                            font.pixelSize: signInLayer.fontSize + 1
                            clip: true

                            Component.onCompleted: {
                                if (text !== signInLayer.passwordText) {
                                    text = signInLayer.passwordText;
                                    cursorPosition = text.length;
                                }
                            }

                            onTextEdited: signInLayer.passwordEdited(text)
                            onAccepted: signInLayer.submitRequested()

                            Keys.onPressed: (ev) => {
                                signInLayer.userActivity();
                                if (ev.key === Qt.Key_CapsLock || ev.key === Qt.Key_NumLock) {
                                    signInLayer.refreshLedsRequested();
                                    return;
                                }
                                if (ev.key === Qt.Key_F2 || (ev.key === Qt.Key_S && (ev.modifiers & Qt.AltModifier))) {
                                    if (signInLayer.sessionsCount > 0) {
                                        signInLayer.openSessionMenuRequested();
                                        ev.accepted = true;
                                    }
                                } else if (ev.key === Qt.Key_Tab) {
                                    if (signInLayer.sessionsCount > 1) {
                                        signInLayer.openSessionMenuRequested();
                                        ev.accepted = true;
                                    } else if (signInLayer.allowPowerActions) {
                                        signInLayer.openPowerMenuRequested();
                                        ev.accepted = true;
                                    }
                                } else if (ev.key === Qt.Key_Backtab) {
                                    if (signInLayer.allowPowerActions) {
                                        signInLayer.openPowerMenuRequested();
                                        ev.accepted = true;
                                    } else if (signInLayer.sessionsCount > 0) {
                                        signInLayer.openSessionMenuRequested();
                                        ev.accepted = true;
                                    }
                                } else if (ev.key === Qt.Key_Escape) {
                                    signInLayer.escapePressed();
                                    ev.accepted = true;
                                }
                            }
                        }
                    }

                    // Show/Hide password peek button
                    Rectangle {
                        visible: signInLayer.passwordText.length > 0 && !signInLayer.authenticating
                        Layout.preferredWidth: 30
                        Layout.preferredHeight: 30
                        radius: signInLayer.cornerRadius
                        color: eyeM.containsMouse ? signInLayer.alpha(signInLayer.cForeground, 0.10) : "transparent"
                        Accessible.role: Accessible.Button
                        Accessible.name: "Reveal password"
                        Behavior on color { ColorAnimation { duration: 100 } }

                        Text {
                            anchors.centerIn: parent
                            text: signInLayer.hasLucide
                                  ? (signInLayer.showPassword ? "\ue0bb" : "\ue0ba")
                                  : (signInLayer.showPassword ? "󰈉" : "󰈈")
                            font.family: signInLayer.iconFontFamily
                            font.pixelSize: Math.max(13, signInLayer.fontSize + 1)
                            color: signInLayer.cOnSurfaceVariant
                        }
                        MouseArea {
                            id: eyeM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onPressed: signInLayer.showPasswordRequested(true)
                            onReleased: { signInLayer.showPasswordRequested(false); passInput.forceActiveFocus(); }
                            onCanceled: signInLayer.showPasswordRequested(false)
                        }
                    }

                    // Submit arrow button
                    Rectangle {
                        readonly property bool canSubmit: signInLayer.passwordText.length > 0 && !signInLayer.authenticating
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                        radius: signInLayer.cornerRadius
                        color: canSubmit
                               ? (subM.containsMouse ? Qt.lighter(signInLayer.cPrimary, 1.12) : signInLayer.cPrimary)
                               : (subM.containsMouse ? signInLayer.alpha(signInLayer.cForeground, 0.10) : "transparent")
                        opacity: signInLayer.authenticating ? 0.62 : 1.0
                        Behavior on color { ColorAnimation { duration: 100 } }
                        Behavior on opacity { NumberAnimation { duration: 100 } }
                        Accessible.role: Accessible.Button
                        Accessible.name: "Unlock"

                        Text {
                            anchors.centerIn: parent
                            text: signInLayer.hasLucide
                                  ? (signInLayer.authenticating ? "\ue296" : "\ue049")
                                  : (signInLayer.authenticating ? "󰔟" : "󰁔")
                            font.family: signInLayer.iconFontFamily
                            font.pixelSize: Math.max(14, signInLayer.fontSize + 1)
                            font.bold: true
                            color: parent.canSubmit
                                   ? signInLayer.cOnPrimary
                                   : signInLayer.cOnSurfaceVariant
                        }
                        MouseArea {
                            id: subM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: signInLayer.submitRequested()
                        }
                    }
                }
            }
        }

        // Styled Caps Lock / Num Lock + Status Feedback Pills (matches LockScreen.qml)
        Column {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 6
            width: 304

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: signInLayer.capsLockOn || signInLayer.numLockOn
                spacing: 6

                Rectangle {
                    visible: signInLayer.capsLockOn
                    height: 24
                    width: capsRow.implicitWidth + 16
                    radius: signInLayer.cornerRadius
                    color: signInLayer.alpha(signInLayer.cSurface, 0.86)
                    border.width: 1
                    border.color: signInLayer.alpha(signInLayer.cWarning, 0.55)
                    Row {
                        id: capsRow
                        anchors.centerIn: parent
                        spacing: 6
                        Text {
                            text: signInLayer.hasLucide ? "\ue1e4" : "󰪛"
                            font.family: signInLayer.iconFontFamily
                            font.pixelSize: signInLayer.fontSizeSmall
                            color: signInLayer.cWarning
                        }
                        Text {
                            text: "Caps Lock"
                            font.family: signInLayer.fontFamily
                            font.pixelSize: signInLayer.fontSizeSmall
                            font.bold: true
                            color: signInLayer.cWarning
                        }
                    }
                }

                Rectangle {
                    visible: signInLayer.numLockOn
                    height: 24
                    width: numRow.implicitWidth + 16
                    radius: signInLayer.cornerRadius
                    color: signInLayer.alpha(signInLayer.cSurface, 0.86)
                    border.width: 1
                    border.color: signInLayer.popupBorderColor
                    Row {
                        id: numRow
                        anchors.centerIn: parent
                        spacing: 6
                        Text {
                            text: signInLayer.hasLucide ? "\ue0ef" : "󰎠"
                            font.family: signInLayer.iconFontFamily
                            font.pixelSize: signInLayer.fontSizeSmall
                            color: signInLayer.cForeground
                        }
                        Text {
                            text: "Num Lock"
                            font.family: signInLayer.fontFamily
                            font.pixelSize: signInLayer.fontSizeSmall
                            font.bold: true
                            color: signInLayer.cForeground
                        }
                    }
                }
            }

            Rectangle {
                visible: signInLayer.statusMessage.length > 0
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(parent.width, statusTxt.implicitWidth + 20)
                height: statusTxt.implicitHeight + 10
                radius: signInLayer.cornerRadius
                color: signInLayer.alpha(signInLayer.cSurface, 0.86)
                border.width: 1
                border.color: signInLayer.statusIsError ? signInLayer.alpha(signInLayer.cError, 0.60) : signInLayer.popupBorderColor

                Text {
                    id: statusTxt
                    anchors.centerIn: parent
                    width: Math.min(284, implicitWidth)
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    text: signInLayer.statusMessage
                    font.family: signInLayer.fontFamily
                    font.pixelSize: signInLayer.fontSizeSmall
                    font.bold: signInLayer.statusIsError
                    color: signInLayer.statusIsError ? signInLayer.cError : signInLayer.cForeground
                }
            }
        }
    }
}
