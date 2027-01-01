import QtQuick
import QtQuick.Layouts
import "../.."
import "../../services"
import ".."

// Collapsible Join Hidden Wi-Fi Network form (extracted from WifiPanel.qml).
Rectangle {
    id: card
    required property var panel
    property alias hiddenSsidField: hiddenSsidInput
    property alias hiddenIdentField: hiddenIdentInput
    property alias hiddenAnonIdentField: hiddenAnonIdentInput
    property alias hiddenPwField: hiddenPwInput
    function resetEye() { hidEyeBtn.checked = false; }

    visible: !!panel && panel.hiddenOpen
    Layout.fillWidth: true
    implicitHeight: hidCol.implicitHeight + 20
    radius: Theme.shapeSmall
    color: Theme.surface_variant
    border.width: 1
    border.color: Theme.alpha(Theme.primary, 0.65)

    ColumnLayout {
        id: hidCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 10
        spacing: 8

        Text {
            Layout.fillWidth: true
            text: "Join Hidden Wi-Fi Network"
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
            color: Theme.foreground
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 30
            radius: Theme.shapeSmall
            color: Theme.surface
            border.width: 1
            border.color: hiddenSsidInput.activeFocus ? Theme.primary : Theme.outline_variant

            TextInput {
                id: hiddenSsidInput
                anchors.fill: parent
                anchors.leftMargin: 8; anchors.rightMargin: 8
                verticalAlignment: TextInput.AlignVCenter
                clip: true; selectByMouse: true
                font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall + 1
                color: Theme.foreground
                selectionColor: Theme.primary; selectedTextColor: Theme.on_primary
                Accessible.role: Accessible.EditableText
                Accessible.name: "Hidden network SSID"
                onAccepted: {
                    if (card.panel.hiddenSecurity === "open") card.panel.submitHidden();
                    else if (card.panel.hiddenSecurity === "wpa-eap") hiddenIdentInput.forceActiveFocus();
                    else hiddenPwInput.forceActiveFocus();
                }
                Keys.onEscapePressed: card.panel.cancelHiddenForm()
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left; anchors.leftMargin: 8
                visible: hiddenSsidInput.text.length === 0
                text: "Network SSID"
                font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall + 1
                color: Theme.outline
            }
        }

        // Security type selector
        RowLayout {
            Layout.fillWidth: true
            spacing: 4

            Repeater {
                model: [
                    { id: "wpa-psk", label: "WPA2/3" },
                    { id: "open",    label: "Open" },
                    { id: "wpa-eap", label: "Enterprise" }
                ]
                delegate: Rectangle {
                    id: secChip
                    required property var modelData
                    readonly property bool sel: card.panel.hiddenSecurity === modelData.id
                    Layout.fillWidth: true
                    implicitHeight: 24
                    radius: Theme.shapeSmall
                    color: sel ? Theme.primary : (scM.containsMouse ? Theme.surface : "transparent")
                    border.width: 1
                    border.color: sel ? Theme.primary : Theme.outline_variant
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: "Hidden network security " + modelData.label

                    Text {
                        anchors.centerIn: parent
                        text: secChip.modelData.label
                        font.family: Theme.fontFamily; font.pixelSize: card.panel.fontSizeMicro; font.bold: secChip.sel
                        color: secChip.sel ? Theme.on_primary : Theme.foreground
                    }
                    MouseArea {
                        id: scM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: card.panel.hiddenSecurity = secChip.modelData.id
                    }
                }
            }
        }

        // EAP method selector for Hidden Enterprise networks
        RowLayout {
            visible: card.panel.hiddenSecurity === "wpa-eap"
            Layout.fillWidth: true
            spacing: 4

            Repeater {
                model: [
                    { id: "peap", label: "PEAP" },
                    { id: "ttls", label: "TTLS" },
                    { id: "pwd",  label: "PWD" }
                ]
                delegate: Rectangle {
                    id: hidEapChip
                    required property var modelData
                    readonly property bool sel: card.panel.hiddenEap === modelData.id
                    Layout.fillWidth: true
                    implicitHeight: 24
                    radius: Theme.shapeSmall
                    color: sel ? Theme.primary : (hidEapM.containsMouse ? Theme.surface : "transparent")
                    border.width: 1
                    border.color: sel ? Theme.primary : Theme.outline_variant
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: "Hidden Enterprise EAP method " + modelData.label

                    Text {
                        anchors.centerIn: parent
                        text: hidEapChip.modelData.label
                        font.family: Theme.fontFamily; font.pixelSize: card.panel.fontSizeMicro; font.bold: hidEapChip.sel
                        color: hidEapChip.sel ? Theme.on_primary : Theme.foreground
                    }
                    MouseArea {
                        id: hidEapM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: card.panel.hiddenEap = hidEapChip.modelData.id
                    }
                }
            }
        }

        // Enterprise Identity
        Rectangle {
            visible: card.panel.hiddenSecurity === "wpa-eap"
            Layout.fillWidth: true
            implicitHeight: 30
            radius: Theme.shapeSmall
            color: Theme.surface
            border.width: 1
            border.color: hiddenIdentInput.activeFocus ? Theme.primary : Theme.outline_variant

            TextInput {
                id: hiddenIdentInput
                anchors.fill: parent
                anchors.leftMargin: 8; anchors.rightMargin: 8
                verticalAlignment: TextInput.AlignVCenter
                clip: true; selectByMouse: true
                font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall + 1
                color: Theme.foreground
                selectionColor: Theme.primary; selectedTextColor: Theme.on_primary
                Accessible.role: Accessible.EditableText
                Accessible.name: "Hidden Enterprise identity username"
                onAccepted: (card.panel.hiddenEap !== "pwd" ? hiddenAnonIdentInput : hiddenPwInput).forceActiveFocus()
                Keys.onTabPressed: (ev) => { (card.panel.hiddenEap !== "pwd" ? hiddenAnonIdentInput : hiddenPwInput).forceActiveFocus(); ev.accepted = true; }
                Keys.onEscapePressed: card.panel.cancelHiddenForm()
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left; anchors.leftMargin: 8
                visible: hiddenIdentInput.text.length === 0
                text: "Identity (username)"
                font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall + 1
                color: Theme.outline
            }
        }

        // Optional Anonymous Identity for Hidden Enterprise PEAP/TTLS
        Rectangle {
            visible: card.panel.hiddenSecurity === "wpa-eap" && card.panel.hiddenEap !== "pwd"
            Layout.fillWidth: true
            implicitHeight: 30
            radius: Theme.shapeSmall
            color: Theme.surface
            border.width: 1
            border.color: hiddenAnonIdentInput.activeFocus ? Theme.primary : Theme.outline_variant

            TextInput {
                id: hiddenAnonIdentInput
                anchors.fill: parent
                anchors.leftMargin: 8; anchors.rightMargin: 8
                verticalAlignment: TextInput.AlignVCenter
                clip: true; selectByMouse: true
                font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall + 1
                color: Theme.foreground
                selectionColor: Theme.primary; selectedTextColor: Theme.on_primary
                Accessible.role: Accessible.EditableText
                Accessible.name: "Hidden Enterprise anonymous identity optional"
                onAccepted: hiddenPwInput.forceActiveFocus()
                Keys.onTabPressed: (ev) => { hiddenPwInput.forceActiveFocus(); ev.accepted = true; }
                Keys.onEscapePressed: card.panel.cancelHiddenForm()
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left; anchors.leftMargin: 8
                visible: hiddenAnonIdentInput.text.length === 0
                text: "Anonymous identity (optional)"
                font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                color: Theme.outline
            }
        }

        // Password field (for wpa-psk and wpa-eap)
        RowLayout {
            visible: card.panel.hiddenSecurity !== "open"
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 30
                radius: Theme.shapeSmall
                color: Theme.surface
                border.width: 1
                border.color: hiddenPwInput.activeFocus ? Theme.primary : Theme.outline_variant

                TextInput {
                    id: hiddenPwInput
                    anchors.fill: parent
                    anchors.leftMargin: 8; anchors.rightMargin: 8
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true; selectByMouse: true
                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall + 1
                    color: Theme.foreground
                    selectionColor: Theme.primary; selectedTextColor: Theme.on_primary
                    echoMode: hidEyeBtn.checked ? TextInput.Normal : TextInput.Password
                    Accessible.role: Accessible.EditableText
                    Accessible.name: "Hidden network password"
                    onAccepted: card.panel.submitHidden()
                    Keys.onEscapePressed: card.panel.cancelHiddenForm()
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left; anchors.leftMargin: 8
                    visible: hiddenPwInput.text.length === 0
                    text: "Password"
                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall + 1
                    color: Theme.outline
                }
            }

            BaseIconButton {
                id: hidEyeBtn
                implicitWidth: 30; implicitHeight: 30
                variant: "outlined"
                iconSize: Math.max(12, Theme.sf(14))
                checkable: true
                icon: checked ? "eye-off" : "eye"
                Accessible.role: Accessible.Button
                Accessible.name: checked ? "Hide password" : "Show password"
                onClicked: checked = !checked
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Item { Layout.fillWidth: true }

            Rectangle {
                implicitWidth: 64; implicitHeight: 26; radius: Theme.shapeSmall
                color: hcM.containsMouse ? Theme.surface : "transparent"
                border.width: 1; border.color: Theme.outline_variant
                Accessible.role: Accessible.Button
                Accessible.name: "Cancel hidden network"
                Text { anchors.centerIn: parent; text: "Cancel"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.foreground }
                MouseArea { id: hcM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: card.panel.cancelHiddenForm() }
            }

            Rectangle {
                id: joinHiddenBtn
                readonly property bool canJoin: hiddenSsidInput.text.trim().length > 0
                    && (card.panel.hiddenSecurity === "open"
                        || (card.panel.hiddenSecurity === "wpa-psk" && hiddenPwInput.text.length > 0)
                        || (card.panel.hiddenSecurity === "wpa-eap" && hiddenIdentInput.text.trim().length > 0 && hiddenPwInput.text.length > 0))
                implicitWidth: 74; implicitHeight: 26; radius: Theme.shapeSmall
                opacity: canJoin ? 1.0 : 0.5
                color: Theme.primary
                Accessible.role: Accessible.Button
                Accessible.name: "Join hidden network"
                Text { anchors.centerIn: parent; text: "Join"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true; color: Theme.on_primary }
                MouseArea { anchors.fill: parent; enabled: joinHiddenBtn.canJoin; cursorShape: Qt.PointingHandCursor; onClicked: card.panel.submitHidden() }
            }
        }
    }
}
