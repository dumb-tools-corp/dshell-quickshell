import QtQuick
import QtQuick.Layouts
import ".."

// Stage 2 of the LockScreen: blurred wallpaper backdrop, avatar/username, Base
// password box with peek/submit, and caps/num-lock + PAM feedback.
Item {
    id: signIn

    required property var lockRoot
    property bool signInOpen: false

    function focusInput() {
        passInput.forceActiveFocus();
    }

    anchors.fill: parent
    opacity: signInOpen ? 1.0 : 0.0
    scale: signInOpen ? 1.0 : 0.96
    visible: opacity > 0.01

    Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

    MouseArea {
        anchors.fill: parent
        onClicked: {
            lockRoot.powerMenuOpen = false;
            lockRoot.confirmPowerAction = "";
            passInput.forceActiveFocus();
            lockRoot.noteActivity();
        }
    }

    Column {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -18
        spacing: 16
        width: 320

        // Brutalist sharp framed avatar
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 116
            height: 116
            radius: Theme.windowRounding
            color: Theme.alpha(Theme.surface, 0.78)
            border.width: 2
            border.color: Theme.primary
            clip: true

            Image {
                id: avatarImg
                anchors.fill: parent
                source: lockRoot.avatarPath
                sourceSize: Qt.size(128, 128)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
                visible: status === Image.Ready
            }

            Column {
                anchors.centerIn: parent
                visible: avatarImg.status !== Image.Ready
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Theme.icon("circle-user")
                    font.family: Theme.iconFontFor("circle-user")
                    font.pixelSize: Theme.iconPx("circle-user", Math.round(58 * Config.fontScale))
                    color: Theme.alpha(Theme.foreground, 0.85)
                }
            }
        }

        // Username
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: lockRoot.displayName
            font.family: Theme.fontFamily
            font.pixelSize: Math.round(28 * Config.fontScale)
            font.weight: Font.DemiBold
            color: "#ffffff"
            style: Text.Raised
            styleColor: Qt.rgba(0, 0, 0, 0.45)
        }

        // Spacer
        Item { width: 1; height: 4 }

        // Base password input with bottom accent, peek, and submit affordances.
        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 304
            height: 42

            Rectangle {
                id: inputBox
                width: parent.width
                height: parent.height
                x: 0
                radius: Theme.controlRadius
                color: Theme.alpha(Theme.surface, passInput.activeFocus ? 0.92 : 0.84)
                border.width: 1
                border.color: lockRoot.statusIsError
                    ? Theme.alpha(Theme.error, 0.75)
                    : (passInput.activeFocus ? Theme.alpha(Theme.primary, 0.85) : Theme.popupBorderColor)
                clip: true
                Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
                Behavior on border.color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

                SequentialAnimation {
                    id: shakeAnim
                    NumberAnimation { target: inputBox; property: "x"; to: -10; duration: 45; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: inputBox; property: "x"; to: 10;  duration: 60; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: inputBox; property: "x"; to: -7;  duration: 55; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: inputBox; property: "x"; to: 5;   duration: 50; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: inputBox; property: "x"; to: 0;   duration: 45; easing.type: Easing.OutQuad }
                }

                Connections {
                    target: signIn.lockRoot
                    function onShakeNonceChanged() {
                        shakeAnim.restart();
                        passInput.forceActiveFocus();
                    }
                }

                // Focus accent line.
                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 2
                    color: lockRoot.statusIsError ? Theme.error
                         : (passInput.activeFocus ? Theme.primary : Theme.outline)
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
                            text: lockRoot.authenticating ? "Signing in…" : (lockRoot.pamPromptText.length > 0 ? lockRoot.pamPromptText : "Password")
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize
                            color: Theme.on_surface_variant
                            elide: Text.ElideRight
                        }

                        TextInput {
                            id: passInput
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            focus: signInOpen && !lockRoot.powerMenuOpen
                            enabled: !lockRoot.authenticating
                            echoMode: lockRoot.showPassword ? TextInput.Normal : TextInput.Password
                            passwordCharacter: "•"
                            passwordMaskDelay: 0
                            color: Theme.foreground
                            selectionColor: Theme.primary
                            selectedTextColor: Theme.on_primary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize + 1
                            clip: true
                            Accessible.role: Accessible.EditableText
                            Accessible.name: lockRoot.pamPromptText.length > 0 ? lockRoot.pamPromptText : "Password"

                            Component.onCompleted: {
                                if (text !== lockRoot.passwordText) {
                                    text = lockRoot.passwordText;
                                    cursorPosition = text.length;
                                }
                            }

                            Connections {
                                target: signIn.lockRoot
                                function onPasswordTextChanged() {
                                    if (passInput.text !== lockRoot.passwordText) {
                                        passInput.text = lockRoot.passwordText;
                                        passInput.cursorPosition = passInput.text.length;
                                    }
                                }
                            }

                            onTextEdited: {
                                lockRoot.passwordText = text;
                                lockRoot.noteActivity();
                                if (lockRoot.statusIsError) {
                                    lockRoot.statusIsError = false;
                                    lockRoot.statusMessage = "";
                                }
                            }

                            onAccepted: lockRoot.submitPassword()

                            Keys.onPressed: (ev) => {
                                lockRoot.noteActivity();
                                if (ev.key === Qt.Key_CapsLock || ev.key === Qt.Key_NumLock) {
                                    capsDelaySignIn.restart();
                                } else if (ev.key === Qt.Key_Tab && lockRoot.allowPowerActions) {
                                    lockRoot.powerFocusIndex = 0;
                                    lockRoot.powerMenuOpen = true;
                                    lockRoot.confirmPowerAction = "";
                                    ev.accepted = true;
                                } else if (ev.key === Qt.Key_Escape) {
                                    if (lockRoot.powerMenuOpen) {
                                        lockRoot.powerMenuOpen = false;
                                        lockRoot.confirmPowerAction = "";
                                    } else if (lockRoot.passwordText.length > 0) {
                                        lockRoot.passwordText = "";
                                        lockRoot.statusMessage = "";
                                        lockRoot.statusIsError = false;
                                    } else {
                                        lockRoot.returnToCurtain();
                                    }
                                    ev.accepted = true;
                                }
                            }
                        }

                        Timer {
                            id: capsDelaySignIn
                            interval: 60
                            repeat: false
                            onTriggered: lockRoot.refreshLockLeds()
                        }
                    }

                    // Show/Hide password peek button
                    Rectangle {
                        visible: lockRoot.passwordText.length > 0 && !lockRoot.authenticating
                        Layout.preferredWidth: 30
                        Layout.preferredHeight: 30
                        radius: Theme.controlRadius
                        color: eyeM.containsMouse ? Theme.stateLayer(Theme.foreground, true, eyeM.pressed, false) : "transparent"
                        Accessible.role: Accessible.Button
                        Accessible.name: "Reveal password"
                        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
                        Text {
                            anchors.centerIn: parent
                            text: Theme.icon(lockRoot.showPassword ? "eye-off" : "eye")
                            font.family: Theme.iconFontFor(lockRoot.showPassword ? "eye-off" : "eye")
                            font.pixelSize: Theme.iconPx(lockRoot.showPassword ? "eye-off" : "eye", Theme.fontSize + 1)
                            color: Theme.on_surface_variant
                        }
                        MouseArea {
                            id: eyeM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onPressed: lockRoot.showPassword = true
                            onReleased: { lockRoot.showPassword = false; passInput.forceActiveFocus(); }
                            onCanceled: lockRoot.showPassword = false
                        }
                    }

                    // Submit arrow button
                    Rectangle {
                        readonly property bool canSubmit: lockRoot.passwordText.length > 0 && !lockRoot.authenticating
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                        radius: Theme.controlRadius
                        color: canSubmit
                               ? (subM.containsMouse ? Qt.lighter(Theme.primary, 1.12) : Theme.primary)
                               : (subM.containsMouse ? Theme.stateLayer(Theme.foreground, true, false, false) : "transparent")
                        opacity: lockRoot.authenticating ? 0.62 : 1.0
                        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
                        Behavior on opacity { NumberAnimation { duration: Theme.motionFastEffectsDuration } }
                        Accessible.role: Accessible.Button
                        Accessible.name: "Unlock"

                        Text {
                            anchors.centerIn: parent
                            readonly property string glyph: lockRoot.authenticating ? "hourglass" : "arrow-right"
                            text: Theme.icon(glyph)
                            font.family: Theme.iconFontFor(glyph)
                            font.pixelSize: Theme.iconPx(glyph, Theme.fontSizeLarge)
                            font.bold: true
                            color: parent.canSubmit ? Theme.on_primary : Theme.on_surface_variant
                        }
                        MouseArea {
                            id: subM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: lockRoot.submitPassword()
                        }
                    }
                }
            }
        }

        // Caps Lock + Num Lock + PAM / Error / Welcome Feedback
        Column {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 6
            width: 304

            Row {
                visible: lockRoot.capsLockOn || lockRoot.numLockOn
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 6

                Rectangle {
                    visible: lockRoot.capsLockOn
                    height: 24
                    width: capsRow.implicitWidth + 16
                    radius: Theme.radiusSm
                    color: Theme.alpha(Theme.surface, 0.86)
                    border.width: 1
                    border.color: Theme.alpha(Theme.warning, 0.55)
                    Row {
                        id: capsRow
                        anchors.centerIn: parent
                        spacing: Theme.spaceXS
                        BaseIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            icon: "arrow-big-up-dash"
                            size: Theme.sf(12)
                            color: Theme.warning
                        }
                        Text {
                            id: capsLabel
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Caps Lock"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.bold: true
                            color: Theme.warning
                        }
                    }
                }

                Rectangle {
                    visible: lockRoot.numLockOn
                    height: 24
                    width: numRow.implicitWidth + 16
                    radius: Theme.radiusSm
                    color: Theme.alpha(Theme.surface, 0.86)
                    border.width: 1
                    border.color: Theme.popupBorderColor
                    Row {
                        id: numRow
                        anchors.centerIn: parent
                        spacing: Theme.spaceXS
                        BaseIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            icon: "pin"
                            size: Theme.sf(12)
                            color: Theme.foreground
                        }
                        Text {
                            id: numLabel
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Num Lock"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.bold: true
                            color: Theme.foreground
                        }
                    }
                }
            }

            Rectangle {
                visible: lockRoot.statusMessage.length > 0
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(parent.width, statusTxt.implicitWidth + 20)
                height: statusTxt.implicitHeight + 10
                radius: Theme.radiusSm
                color: Theme.alpha(Theme.surface, 0.86)
                border.width: 1
                border.color: lockRoot.statusIsError ? Theme.alpha(Theme.error, 0.6) : Theme.popupBorderColor

                Text {
                    id: statusTxt
                    anchors.centerIn: parent
                    width: Math.min(284, implicitWidth)
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    text: lockRoot.statusMessage
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: lockRoot.statusIsError
                    color: lockRoot.statusIsError ? Theme.error : Theme.foreground
                }
            }
        }
    }
}
