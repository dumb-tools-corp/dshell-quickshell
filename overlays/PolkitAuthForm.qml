import QtQuick
import QtQuick.Layouts
import ".."

// Authentication form body for PolkitDialog (multi-identity picker,
// password field with reveal toggle, Caps Lock & error banners, action buttons).
ColumnLayout {
    id: form

    property var identityList: []
    property string authUser: ""
    property bool showPw: false
    property bool isBusy: false
    property bool isError: false
    property bool responseVisible: false
    property string inputPrompt: "Password"
    property string statusText: ""
    property string actionLabel: "Authenticate"

    property alias passwordText: pwIn.text

    signal identitySelected(var item)
    signal submitRequested()
    signal cancelRequested()
    signal capsLockKeyPressed()
    signal revealChanged(bool show)

    function identityName(item) {
        if (!item) return "";
        if (typeof item === "string") return item;
        return String(item.displayName || item.userName || item.name || item.user || "");
    }

    function clearInput() {
        pwIn.text = "";
    }

    function focusInput() {
        pwIn.forceActiveFocus();
    }

    function clearAndFocus() {
        pwIn.text = "";
        pwIn.forceActiveFocus();
    }

    spacing: 14

    // Multi-identity selector (shown when polkit allows choosing among multiple admin users)
    ColumnLayout {
        visible: form.identityList.length > 1
        Layout.fillWidth: true
        spacing: 6

        Text {
            text: "IDENTITY"
            font.family: Theme.fontFamily
            font.pixelSize: Math.max(9, Theme.fontSizeSmall - 2)
            font.bold: true
            color: Theme.on_surface_variant
        }

        Flow {
            Layout.fillWidth: true
            spacing: 6

            Repeater {
                model: form.identityList
                delegate: Rectangle {
                    id: idChip
                    required property var modelData
                    readonly property string label: form.identityName(modelData)
                    readonly property bool isCurrent: label.length > 0 && label === form.authUser
                    height: 28
                    width: idChipTxt.implicitWidth + 18
                    radius: Config.cornerRadius
                    activeFocusOnTab: true
                    color: isCurrent ? Theme.primary : ((idChipM.containsMouse || activeFocus) ? Theme.surface_variant : Theme.alpha(Theme.surface_variant, 0.6))
                    border.width: activeFocus ? 1.5 : 1
                    border.color: activeFocus ? Theme.foreground : (isCurrent ? Theme.primary : Theme.outline_variant)
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: "Authenticate as " + label
                    Keys.onReturnPressed: form.identitySelected(modelData)
                    Keys.onEnterPressed: form.identitySelected(modelData)
                    Keys.onSpacePressed: form.identitySelected(modelData)

                    Text {
                        id: idChipTxt
                        anchors.centerIn: parent
                        text: idChip.label
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.bold: idChip.isCurrent
                        color: idChip.isCurrent ? Theme.on_primary : Theme.foreground
                    }

                    MouseArea {
                        id: idChipM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: form.identitySelected(idChip.modelData)
                    }
                }
            }
        }
    }

    // Password input box
    Rectangle {
        Layout.fillWidth: true
        height: 40
        radius: Config.cornerRadius
        color: Theme.surface_variant
        border.width: 1
        border.color: pwIn.activeFocus ? Theme.primary : Theme.outline_variant
        clip: true

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 2
            color: form.isError ? Theme.error : Theme.primary
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 6
            anchors.bottomMargin: 2
            spacing: 6

            TextInput {
                id: pwIn
                Layout.fillWidth: true
                Layout.fillHeight: true
                verticalAlignment: Text.AlignVCenter
                focus: true
                activeFocusOnTab: true
                enabled: !form.isBusy
                KeyNavigation.tab: cancelBtn
                KeyNavigation.backtab: authBtn
                echoMode: (form.showPw || form.responseVisible) ? TextInput.Normal : TextInput.Password
                passwordCharacter: "•"
                color: Theme.foreground
                selectionColor: Theme.primary
                selectedTextColor: Theme.on_primary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize
                clip: true
                Accessible.role: Accessible.EditableText
                Accessible.name: form.inputPrompt
                onAccepted: form.submitRequested()
                Keys.onPressed: (ev) => {
                    if (ev.key === Qt.Key_CapsLock) form.capsLockKeyPressed();
                }

                Component.onCompleted: Qt.callLater(() => forceActiveFocus())

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: pwIn.text.length === 0
                    text: form.isBusy ? "Authenticating…" : form.inputPrompt
                    color: Theme.on_surface_variant
                    font: pwIn.font
                }
            }

            Rectangle {
                width: 28
                height: 28
                radius: Config.cornerRadius
                color: eyeM.containsMouse ? Theme.alpha(Theme.foreground, 0.1) : "transparent"
                Accessible.role: Accessible.Button
                Accessible.name: "Reveal password"
                Text {
                    anchors.centerIn: parent
                    text: Theme.icon(form.showPw ? "󰈉" : "󰈈")
                    color: Theme.on_surface_variant
                    font.family: Theme.iconFontFor(form.showPw ? "󰈉" : "󰈈")
                    font.pixelSize: Theme.fontSize
                }
                MouseArea {
                    id: eyeM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPressed: form.revealChanged(true)
                    onReleased: { form.revealChanged(false); pwIn.forceActiveFocus(); }
                    onCanceled: form.revealChanged(false)
                }
            }
        }
    }

    Text {
        visible: ShellState.capsLockOn
        Layout.fillWidth: true
        text: "󰪛  Caps Lock is on"
        font.family: Theme.fontFamily
        font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
        font.bold: true
        color: Theme.warning
    }

    Text {
        visible: text.length > 0
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        text: form.statusText
        font.family: Theme.fontFamily
        font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
        font.bold: true
        color: (!form.isBusy && form.isError) ? Theme.error : Theme.on_surface_variant
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Item { Layout.fillWidth: true }

        Rectangle {
            id: cancelBtn
            width: 92
            height: 32
            radius: Config.cornerRadius
            activeFocusOnTab: true
            KeyNavigation.tab: authBtn
            KeyNavigation.backtab: pwIn
            color: (cM.containsMouse || activeFocus) ? Theme.surface_variant : "transparent"
            border.width: activeFocus ? 1.5 : 1
            border.color: activeFocus ? Theme.primary : Theme.outline_variant
            Accessible.role: Accessible.Button
            Accessible.name: "Cancel authentication"
            Keys.onReturnPressed: form.cancelRequested()
            Keys.onEnterPressed: form.cancelRequested()
            Keys.onSpacePressed: form.cancelRequested()
            Text {
                anchors.centerIn: parent
                text: "Cancel"
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
            }
            MouseArea {
                id: cM
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: form.cancelRequested()
            }
        }

        Rectangle {
            id: authBtn
            width: Math.max(128, authBtnTxt.implicitWidth + 28)
            height: 32
            radius: Config.cornerRadius
            activeFocusOnTab: true
            KeyNavigation.tab: pwIn
            KeyNavigation.backtab: cancelBtn
            opacity: form.isBusy ? 0.72 : 1.0
            color: (aM.containsMouse || activeFocus) ? Qt.lighter(Theme.primary, 1.1) : Theme.primary
            border.width: activeFocus ? 1.5 : 0
            border.color: Theme.foreground
            Accessible.role: Accessible.Button
            Accessible.name: authBtnTxt.text
            Keys.onReturnPressed: form.submitRequested()
            Keys.onEnterPressed: form.submitRequested()
            Keys.onSpacePressed: form.submitRequested()
            Text {
                id: authBtnTxt
                anchors.centerIn: parent
                text: form.isBusy ? "Authenticating…" : form.actionLabel
                color: Theme.on_primary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
            }
            MouseArea {
                id: aM
                anchors.fill: parent
                enabled: !form.isBusy
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: form.submitRequested()
            }
        }
    }
}
