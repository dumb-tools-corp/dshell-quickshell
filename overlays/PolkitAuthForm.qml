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
                delegate: BaseChip {
                    id: idChip
                    required property var modelData
                    readonly property string lbl: form.identityName(modelData)
                    variant: "filter"
                    chipHeight: 30
                    label: lbl
                    selected: lbl.length > 0 && lbl === form.authUser
                    onClicked: form.identitySelected(idChip.modelData)
                }
            }
        }
    }

    // M3 Expressive Filled Password Field
    Rectangle {
        Layout.fillWidth: true
        height: 44
        topLeftRadius: Theme.shapeSmall
        topRightRadius: Theme.shapeSmall
        bottomLeftRadius: 0
        bottomRightRadius: 0
        color: Theme.surfaceContainerHighest
        clip: true

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: (pwIn.activeFocus || form.isError) ? 2 : 1
            color: form.isError ? Theme.error : (pwIn.activeFocus ? Theme.primary : Theme.outline)
            Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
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

            BaseIconButton {
                icon: form.showPw ? "eye-off" : "eye"
                variant: "standard"
                size: "sm"
                iconSize: Theme.sf(16)
                accessibleName: "Reveal password"
                onClicked: {
                    form.revealChanged(!form.showPw);
                    pwIn.forceActiveFocus();
                }
            }
        }
    }

    RowLayout {
        visible: ShellState.capsLockOn
        Layout.fillWidth: true
        spacing: Theme.spaceXS

        BaseIcon {
            icon: "arrow-big-up-dash"
            size: Theme.sf(12)
            color: Theme.warning
        }

        Text {
            Layout.fillWidth: true
            text: "Caps Lock is on"
            font.family: Theme.fontFamily
            font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
            font.bold: true
            color: Theme.warning
        }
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

        BaseLoadingIndicator {
            visible: form.isBusy
            running: form.isBusy
            indicatorSize: 22
        }

        Item { Layout.fillWidth: true }

        BaseButton {
            id: cancelBtn
            variant: "outlined"
            size: "sm"
            label: "Cancel"
            accessibleName: "Cancel authentication"
            onClicked: form.cancelRequested()
        }

        BaseButton {
            id: authBtn
            variant: "filled"
            size: "sm"
            enabled: !form.isBusy
            label: form.isBusy ? "Authenticating…" : form.actionLabel
            onClicked: form.submitRequested()
        }
    }
}
