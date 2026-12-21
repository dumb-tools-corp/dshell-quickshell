import QtQuick
import QtQuick.Layouts
import "../.."
import "../../services"
import ".."

// Inline Wi-Fi password / 802.1X Enterprise auth prompt card (extracted from WifiPanel.qml).
Rectangle {
    id: card
    required property var panel
    property alias identField: identInput
    property alias anonIdentField: anonIdentInput
    property alias pwField: pwInput
    function resetEye() { eyeBtn.active = false; }

    Layout.fillWidth: true
    visible: !!panel && panel.promptNet !== null
    implicitHeight: pwdCol.implicitHeight + 20
    radius: Config.cornerRadius
    color: Theme.surface_variant
    border.color: Theme.primary
    border.width: 1

    ColumnLayout {
        id: pwdCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 10
        spacing: 8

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
        RowLayout {
            visible: card.panel.promptIsEnterprise
            Layout.fillWidth: true
            spacing: 4

            Repeater {
                model: [
                    { id: "peap", label: "PEAP" },
                    { id: "ttls", label: "TTLS" },
                    { id: "pwd",  label: "PWD" }
                ]
                delegate: Rectangle {
                    id: entEapChip
                    required property var modelData
                    readonly property bool sel: card.panel.enterpriseEap === modelData.id
                    Layout.fillWidth: true
                    implicitHeight: 24
                    radius: Config.cornerRadius
                    color: sel ? Theme.primary : (entEapM.containsMouse ? Theme.surface : "transparent")
                    border.width: 1
                    border.color: sel ? Theme.primary : Theme.outline_variant
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: "EAP method " + modelData.label

                    Text {
                        anchors.centerIn: parent
                        text: entEapChip.modelData.label
                        font.family: Theme.fontFamily
                        font.pixelSize: card.panel.fontSizeMicro
                        font.bold: entEapChip.sel
                        color: entEapChip.sel ? Theme.on_primary : Theme.foreground
                    }
                    MouseArea {
                        id: entEapM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: card.panel.enterpriseEap = entEapChip.modelData.id
                    }
                }
            }
        }

        // Identity (username) input for WPA2/3-Enterprise (802.1X)
        Rectangle {
            visible: card.panel.promptIsEnterprise
            Layout.fillWidth: true
            implicitHeight: 30
            radius: Config.cornerRadius
            color: Theme.surface
            border.color: identInput.activeFocus ? Theme.primary : Theme.outline_variant
            border.width: 1

            TextInput {
                id: identInput
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                selectByMouse: true
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall + 1
                color: Theme.foreground
                selectionColor: Theme.primary
                selectedTextColor: Theme.on_primary
                Accessible.role: Accessible.EditableText
                Accessible.name: "Enterprise identity username"
                onAccepted: (card.panel.enterpriseEap !== "pwd" ? anonIdentInput : pwInput).forceActiveFocus()
                Keys.onTabPressed: (ev) => { (card.panel.enterpriseEap !== "pwd" ? anonIdentInput : pwInput).forceActiveFocus(); ev.accepted = true; }
                Keys.onEscapePressed: card.panel.cancelPrompt()
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 8
                visible: identInput.text.length === 0
                text: "Identity (username)"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall + 1
                color: Theme.outline
            }
        }

        // Optional Anonymous Identity input for PEAP / TTLS
        Rectangle {
            visible: card.panel.promptIsEnterprise && card.panel.enterpriseEap !== "pwd"
            Layout.fillWidth: true
            implicitHeight: 30
            radius: Config.cornerRadius
            color: Theme.surface
            border.color: anonIdentInput.activeFocus ? Theme.primary : Theme.outline_variant
            border.width: 1

            TextInput {
                id: anonIdentInput
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                selectByMouse: true
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall + 1
                color: Theme.foreground
                selectionColor: Theme.primary
                selectedTextColor: Theme.on_primary
                Accessible.role: Accessible.EditableText
                Accessible.name: "Anonymous identity optional"
                onAccepted: pwInput.forceActiveFocus()
                Keys.onTabPressed: (ev) => { pwInput.forceActiveFocus(); ev.accepted = true; }
                Keys.onEscapePressed: card.panel.cancelPrompt()
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 8
                visible: anonIdentInput.text.length === 0
                text: "Anonymous identity (optional)"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.outline
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 30
                radius: Config.cornerRadius
                color: Theme.surface
                border.color: pwInput.activeFocus ? Theme.primary : Theme.outline_variant
                border.width: 1

                TextInput {
                    id: pwInput
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    selectByMouse: true
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall + 1
                    color: Theme.foreground
                    selectionColor: Theme.primary
                    selectedTextColor: Theme.on_primary
                    echoMode: eyeBtn.active ? TextInput.Normal : TextInput.Password
                    Accessible.role: Accessible.EditableText
                    Accessible.name: "Wi-Fi password"
                    onAccepted: card.panel.submitPassword()
                    Keys.onEscapePressed: card.panel.cancelPrompt()
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 8
                    visible: pwInput.text.length === 0
                    text: "Enter password"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall + 1
                    color: Theme.outline
                }
            }

            IconButton {
                id: eyeBtn
                implicitWidth: 30
                implicitHeight: 30
                glyph: active ? "󰈉" : "󰈈"
                Accessible.role: Accessible.Button
                Accessible.name: active ? "Hide password" : "Show password"
                onClicked: active = !active
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Item { Layout.fillWidth: true }

            Rectangle {
                implicitWidth: 64
                implicitHeight: 26
                radius: Config.cornerRadius
                color: cancelMouse.containsMouse ? Theme.surface : "transparent"
                border.color: Theme.outline_variant
                border.width: 1
                Accessible.role: Accessible.Button
                Accessible.name: "Cancel authentication"

                Text {
                    anchors.centerIn: parent
                    text: "Cancel"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.foreground
                }

                MouseArea {
                    id: cancelMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: card.panel.cancelPrompt()
                }
            }

            Rectangle {
                id: connectBtn
                readonly property bool canSubmit: card.panel.promptIsEnterprise
                    ? (identInput.text.trim().length > 0 && pwInput.text.length > 0)
                    : (pwInput.text.length > 0)
                implicitWidth: 78
                implicitHeight: 26
                radius: Config.cornerRadius
                opacity: canSubmit ? 1.0 : 0.5
                color: Theme.primary
                Accessible.role: Accessible.Button
                Accessible.name: "Connect to Wi-Fi network"

                Text {
                    anchors.centerIn: parent
                    text: "Connect"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                    color: Theme.on_primary
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: connectBtn.canSubmit
                    cursorShape: Qt.PointingHandCursor
                    onClicked: card.panel.submitPassword()
                }
            }
        }
    }
}
