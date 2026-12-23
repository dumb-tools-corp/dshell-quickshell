import QtQuick
import QtQuick.Layouts
import "../.."
import "../../services"
import ".."

// Material 3 Expressive Wi-Fi password / 802.1X Enterprise auth prompt card.
M3Card {
    id: card
    required property var panel
    property alias identField: identInput.inputItem
    property alias anonIdentField: anonIdentInput.inputItem
    property alias pwField: pwInput.inputItem
    function resetEye() { eyeBtn.checked = false; }

    visible: !!panel && panel.promptNet !== null
    variant: "elevated"
    padding: 12
    spacing: 10
    border.width: 1
    border.color: Theme.primary

    Text {
        Layout.fillWidth: true
        text: (card.panel.promptIsEnterprise ? "Enterprise login for " : "Password for ")
              + (card.panel.promptNet ? card.panel.promptNet.name : "")
        elide: Text.ElideRight
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        font.bold: true
        color: Theme.foreground
    }

    // EAP method selector for WPA2/3-Enterprise (802.1X)
    M3ConnectedButtonGroup {
        visible: card.panel.promptIsEnterprise
        Layout.fillWidth: true
        fillWidth: true
        buttonHeight: 28
        horizontalPadding: 8
        showCheckIcon: false
        currentValue: card.panel.enterpriseEap
        options: [
            { id: "peap", label: "PEAP" },
            { id: "ttls", label: "TTLS" },
            { id: "pwd",  label: "PWD" }
        ]
        onSelected: (v) => card.panel.enterpriseEap = String(v)
    }

    M3TextField {
        id: identInput
        visible: card.panel.promptIsEnterprise
        Layout.fillWidth: true
        fieldHeight: 34
        leadingIcon: "person"
        placeholder: "Identity (username)"
        onAccepted: (card.panel.enterpriseEap !== "pwd" ? anonIdentInput : pwInput).forceInputFocus()
    }

    M3TextField {
        id: anonIdentInput
        visible: card.panel.promptIsEnterprise && card.panel.enterpriseEap !== "pwd"
        Layout.fillWidth: true
        fieldHeight: 34
        leadingIcon: "badge"
        placeholder: "Anonymous identity (optional)"
        onAccepted: pwInput.forceInputFocus()
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        M3TextField {
            id: pwInput
            Layout.fillWidth: true
            fieldHeight: 34
            leadingIcon: "lock"
            passwordMode: !eyeBtn.checked
            placeholder: "Enter password"
            onAccepted: card.panel.submitPassword()
        }

        M3IconButton {
            id: eyeBtn
            icon: checked ? "visibility_off" : "visibility"
            variant: "tonal"
            checkable: true
            checked: false
            buttonSize: 34
            iconSize: Theme.sf(15)
            accessibleName: checked ? "Hide password" : "Show password"
            onClicked: checked = !checked
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Item { Layout.fillWidth: true }

        M3Button {
            variant: "outlined"
            size: "xs"
            label: "Cancel"
            accessibleName: "Cancel authentication"
            onClicked: card.panel.cancelPrompt()
        }

        M3Button {
            readonly property bool canSubmit: card.panel.promptIsEnterprise
                ? (identInput.text.trim().length > 0 && pwInput.text.length > 0)
                : (pwInput.text.length > 0)
            variant: "filled"
            size: "xs"
            label: "Connect"
            enabled: canSubmit
            accessibleName: "Connect to Wi-Fi network"
            onClicked: card.panel.submitPassword()
        }
    }
}
