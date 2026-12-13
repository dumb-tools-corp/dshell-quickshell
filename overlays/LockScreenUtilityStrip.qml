import QtQuick
import QtQuick.Layouts
import ".."

// Shared bottom-right LockScreen utility strip: keyboard layout, network,
// battery, and the Windows 11 power menu popover.
Item {
    id: strip

    required property var lockRoot

    function focusPowerMenu() {
        powerMenuFocus.forceActiveFocus();
    }

    anchors.right: parent.right
    anchors.bottom: parent.bottom
    anchors.rightMargin: 28
    anchors.bottomMargin: 24
    width: utilRow.implicitWidth
    height: utilRow.implicitHeight

    // Upward Windows 11 Power Menu Popover (keyboard + mouse accessible)
    Rectangle {
        id: powerMenuFocus
        visible: lockRoot.signInOpen && lockRoot.powerMenuOpen && lockRoot.allowPowerActions
        focus: visible
        anchors.right: parent.right
        anchors.bottom: utilRow.top
        anchors.bottomMargin: 8
        width: 184
        implicitHeight: pmCol.implicitHeight + 12
        radius: Config.cornerRadius
        color: Theme.alpha(Theme.surface, 0.94)
        border.width: 1
        border.color: Theme.popupBorderColor

        Keys.onPressed: (ev) => {
            lockRoot.noteActivity();
            const n = lockRoot.powerActions.length;
            if (ev.key === Qt.Key_Down || ev.key === Qt.Key_Tab) {
                lockRoot.powerFocusIndex = (lockRoot.powerFocusIndex + 1) % n;
                lockRoot.confirmPowerAction = "";
                ev.accepted = true;
            } else if (ev.key === Qt.Key_Up || ev.key === Qt.Key_Backtab) {
                lockRoot.powerFocusIndex = (lockRoot.powerFocusIndex - 1 + n) % n;
                lockRoot.confirmPowerAction = "";
                ev.accepted = true;
            } else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter || ev.key === Qt.Key_Space) {
                const act = lockRoot.powerActions[lockRoot.powerFocusIndex];
                if (act) lockRoot.triggerPowerAction(act.id);
                ev.accepted = true;
            } else if (ev.key === Qt.Key_Escape) {
                lockRoot.powerMenuOpen = false;
                lockRoot.confirmPowerAction = "";
                ev.accepted = true;
            }
        }

        ColumnLayout {
            id: pmCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 6
            spacing: 2

            Repeater {
                model: lockRoot.powerActions
                delegate: Rectangle {
                    id: pmItem
                    required property var modelData
                    required property int index
                    readonly property bool armed: lockRoot.confirmPowerAction === modelData.id
                    readonly property bool kbFocused: powerMenuFocus.activeFocus && lockRoot.powerFocusIndex === index
                    readonly property color armedBg: modelData.danger ? Theme.error : Theme.warning
                    readonly property color armedFg: modelData.danger ? Theme.on_error : Theme.on_warning
                    Layout.fillWidth: true
                    height: 34
                    radius: Config.cornerRadius
                    color: armed ? armedBg
                         : (pmM.containsMouse || kbFocused ? Theme.surface_variant : "transparent")
                    border.width: kbFocused && !armed ? 1 : 0
                    border.color: Theme.primary
                    Accessible.role: Accessible.MenuItem
                    Accessible.name: armed ? ("Confirm " + modelData.label) : modelData.label

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 10
                        Text {
                            text: pmItem.modelData.glyph
                            font.family: Theme.fontFamily; font.pixelSize: Theme.fontSize + 1
                            color: pmItem.armed ? pmItem.armedFg : (pmItem.modelData.danger && (pmM.containsMouse || pmItem.kbFocused) ? Theme.error : Theme.foreground)
                        }
                        Text {
                            Layout.fillWidth: true
                            text: pmItem.armed ? ("Confirm " + pmItem.modelData.label) : pmItem.modelData.label
                            font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                            font.bold: pmItem.armed
                            color: pmItem.armed ? pmItem.armedFg : Theme.foreground
                        }
                    }

                    MouseArea {
                        id: pmM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: lockRoot.powerFocusIndex = pmItem.index
                        onClicked: lockRoot.triggerPowerAction(pmItem.modelData.id)
                    }
                }
            }
        }
    }

    Row {
        id: utilRow
        spacing: 10

        // Clickable XKB Keyboard Layout badge
        Rectangle {
            visible: lockRoot.keyboardLayout.length > 0
            height: 36
            width: kbdUtilRow.implicitWidth + 18
            radius: Config.cornerRadius
            color: kbdM.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(0, 0, 0, lockRoot.signInOpen ? 0.34 : 0.26)
            Accessible.role: Accessible.Button
            Accessible.name: "Switch keyboard layout (" + lockRoot.keyboardLayout + ")"
            Row {
                id: kbdUtilRow
                anchors.centerIn: parent
                spacing: 5
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "󰌌"
                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeLarge
                    color: "#ffffff"
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: lockRoot.keyboardLayout
                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
                    color: "#ffffff"
                }
            }
            MouseArea {
                id: kbdM
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (typeof ShellState.switchKeyboardLayout === "function") {
                        ShellState.switchKeyboardLayout();
                    }
                    lockRoot.noteActivity();
                }
            }
        }

        // Network indicator (supports wired Ethernet + Wi-Fi + VPN via WifiState)
        Rectangle {
            height: 36
            width: netUtilRow.implicitWidth + 18
            radius: Config.cornerRadius
            color: Qt.rgba(0, 0, 0, lockRoot.signInOpen ? 0.34 : 0.26)
            Row {
                id: netUtilRow
                anchors.centerIn: parent
                spacing: 6
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: lockRoot.netIcon
                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeLarge
                    color: "#ffffff"
                }
                Text {
                    visible: !Config.lockScreenPrivacy && lockRoot.signInOpen && lockRoot.netConnected && lockRoot.netLabel.length > 0
                    anchors.verticalCenter: parent.verticalCenter
                    text: lockRoot.netLabel
                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                    color: Qt.rgba(1, 1, 1, 0.88)
                }
            }
        }

        // Battery indicator
        Rectangle {
            visible: Battery.hasBattery
            height: 36
            width: batUtilRow.implicitWidth + 18
            radius: Config.cornerRadius
            color: Qt.rgba(0, 0, 0, lockRoot.signInOpen ? 0.34 : 0.26)
            Row {
                id: batUtilRow
                anchors.centerIn: parent
                spacing: 6
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Battery.icon
                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeLarge
                    color: Battery.percent <= 20 && !Battery.plugged ? Theme.error : "#ffffff"
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Battery.percentage + "%"
                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
                    color: "#ffffff"
                }
            }
        }

        // Windows 11 Power Menu Icon Button (shown on Sign-In screen when allowed)
        Rectangle {
            visible: lockRoot.signInOpen && lockRoot.allowPowerActions
            width: 36
            height: 36
            radius: Config.cornerRadius
            color: lockRoot.powerMenuOpen || pwrBtnM.containsMouse
                   ? Qt.rgba(1, 1, 1, 0.18)
                   : Qt.rgba(0, 0, 0, 0.34)
            border.width: lockRoot.powerMenuOpen ? 1 : 0
            border.color: Qt.rgba(1, 1, 1, 0.28)
            Accessible.role: Accessible.Button
            Accessible.name: "Power options"

            Text {
                anchors.centerIn: parent
                text: "󰐥"
                font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeLarge + 1
                color: "#ffffff"
            }

            MouseArea {
                id: pwrBtnM
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    lockRoot.powerFocusIndex = 0;
                    lockRoot.powerMenuOpen = !lockRoot.powerMenuOpen;
                    lockRoot.confirmPowerAction = "";
                    lockRoot.noteActivity();
                }
            }
        }
    }
}
