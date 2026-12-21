import QtQuick
import QtQuick.Layouts
import "../.."
import "../../services"
import ".."

// Collapsible Start Wi-Fi Hotspot form supporting exclusive, Ethernet-sharing & concurrent AP+STA
// (extracted from WifiPanel.qml).
Rectangle {
    id: hsFormCard
    required property var panel
    property alias hsSsidField: hsSsidInput
    property alias hsPwField: hsPwInput
    function resetEye() { hsEyeBtn.active = false; }

    visible: !!panel && panel.hotspotOpen && !WifiState.hotspotActive
    Layout.fillWidth: true
    implicitHeight: hsFormCol.implicitHeight + 20
    radius: Config.cornerRadius
    color: Theme.surface_variant
    border.width: 1
    border.color: Theme.alpha(Theme.warning, 0.65)

    readonly property bool concurrentActiveChoice: WifiState.isConnected && WifiState.hotspotSupportsConcurrent && panel.hotspotKeepWifi
    readonly property bool bandLockedToSta: concurrentActiveChoice && WifiState.hotspotSameChannelOnly

    ColumnLayout {
        id: hsFormCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 10
        spacing: 8

        Text {
            Layout.fillWidth: true
            text: "Create Wi-Fi Hotspot"
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
            color: Theme.foreground
        }

        // Wired Ethernet sharing callout when on Ethernet without Wi-Fi STA
        Rectangle {
            visible: WifiState.wiredConnected && !WifiState.isConnected
            Layout.fillWidth: true
            implicitHeight: wiredShareRow.implicitHeight + 12
            radius: Config.cornerRadius
            color: Theme.alpha(Theme.success, 0.12)
            border.width: 1
            border.color: Theme.alpha(Theme.success, 0.45)

            RowLayout {
                id: wiredShareRow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                spacing: 6

                Text {
                    text: Theme.icon("󰈀")
                    font.family: Theme.iconFontFor("󰈀")
                    font.pixelSize: Theme.fontSize
                    color: Theme.success
                }

                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    text: "Share wired connection via Wi-Fi hotspot"
                    font.family: Theme.fontFamily
                    font.pixelSize: hsFormCard.panel.fontSizeMicro
                    color: Theme.foreground
                }
            }
        }

        // Concurrent virtual AP toggle when already connected to Wi-Fi and hardware supports AP+STA
        Rectangle {
            visible: WifiState.isConnected && WifiState.hotspotSupportsConcurrent
            Layout.fillWidth: true
            implicitHeight: concRow.implicitHeight + 14
            radius: Config.cornerRadius
            color: hsFormCard.panel.hotspotKeepWifi ? Theme.alpha(Theme.primary, 0.10) : Theme.surface
            border.width: 1
            border.color: hsFormCard.panel.hotspotKeepWifi ? Theme.alpha(Theme.primary, 0.45) : Theme.outline_variant

            RowLayout {
                id: concRow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                spacing: 8

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        Layout.fillWidth: true
                        text: "Keep current Wi-Fi connected (virtual AP)"
                        wrapMode: Text.WordWrap
                        font.family: Theme.fontFamily
                        font.pixelSize: hsFormCard.panel.fontSizeMicro
                        font.bold: true
                        color: Theme.foreground
                    }

                    Text {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        text: {
                            if (!hsFormCard.panel.hotspotKeepWifi) return "Disconnects " + WifiState.ssid + " while hotspot runs";
                            const ch = WifiState.hotspotChannelInfo.length > 0
                                ? (" · matches " + WifiState.hotspotChannelInfo)
                                : " · matches current Wi-Fi channel";
                            return "Shares " + WifiState.ssid + " via ap0" + ch;
                        }
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.max(8, hsFormCard.panel.fontSizeMicro - 1)
                        color: Theme.on_surface_variant
                    }
                }

                ToggleSwitch {
                    checked: hsFormCard.panel.hotspotKeepWifi
                    Accessible.role: Accessible.CheckBox
                    Accessible.name: "Keep current Wi-Fi connected using virtual AP"
                    onToggled: hsFormCard.panel.hotspotKeepWifi = !hsFormCard.panel.hotspotKeepWifi
                }
            }
        }

        // Exclusive hotspot notice when adapter cannot run concurrent AP+STA
        Rectangle {
            visible: WifiState.isConnected && !WifiState.hotspotSupportsConcurrent
            Layout.fillWidth: true
            implicitHeight: exclRow.implicitHeight + 12
            radius: Config.cornerRadius
            color: Theme.alpha(Theme.warning, 0.10)
            border.width: 1
            border.color: Theme.alpha(Theme.warning, 0.35)

            RowLayout {
                id: exclRow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                spacing: 6

                Text {
                    text: Theme.icon("󰋼")
                    font.family: Theme.iconFontFor("󰋼")
                    font.pixelSize: Theme.fontSize
                    color: Theme.warning
                }

                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    text: "Hotspot will temporarily disconnect " + WifiState.ssid + " (adapter uses exclusive AP mode)."
                    font.family: Theme.fontFamily
                    font.pixelSize: hsFormCard.panel.fontSizeMicro
                    color: Theme.on_surface_variant
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 30
            radius: Config.cornerRadius
            color: Theme.surface
            border.width: 1
            border.color: hsSsidInput.activeFocus ? Theme.warning : Theme.outline_variant

            TextInput {
                id: hsSsidInput
                anchors.fill: parent
                anchors.leftMargin: 8; anchors.rightMargin: 8
                verticalAlignment: TextInput.AlignVCenter
                clip: true; selectByMouse: true
                text: "Quickshell-AP"
                font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall + 1
                color: Theme.foreground
                selectionColor: Theme.primary; selectedTextColor: Theme.on_primary
                Accessible.role: Accessible.EditableText
                Accessible.name: "Hotspot name SSID"
                onAccepted: hsPwInput.forceActiveFocus()
                Keys.onEscapePressed: hsFormCard.panel.cancelHotspotForm()
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left; anchors.leftMargin: 8
                visible: hsSsidInput.text.length === 0
                text: "Hotspot name (SSID)"
                font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall + 1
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
                border.width: 1
                border.color: hsPwInput.activeFocus ? Theme.warning : Theme.outline_variant

                TextInput {
                    id: hsPwInput
                    anchors.fill: parent
                    anchors.leftMargin: 8; anchors.rightMargin: 8
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true; selectByMouse: true
                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall + 1
                    color: Theme.foreground
                    selectionColor: Theme.primary; selectedTextColor: Theme.on_primary
                    echoMode: hsEyeBtn.active ? TextInput.Normal : TextInput.Password
                    Accessible.role: Accessible.EditableText
                    Accessible.name: "Hotspot password"
                    onAccepted: hsFormCard.panel.submitHotspot()
                    Keys.onEscapePressed: hsFormCard.panel.cancelHotspotForm()
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left; anchors.leftMargin: 8
                    visible: hsPwInput.text.length === 0
                    text: "Password (8+ chars, or blank for auto)"
                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                    color: Theme.outline
                }
            }

            IconButton {
                id: hsEyeBtn
                implicitWidth: 30; implicitHeight: 30
                glyph: active ? "󰈉" : "󰈈"
                Accessible.role: Accessible.Button
                Accessible.name: active ? "Hide hotspot password" : "Show hotspot password"
                onClicked: active = !active
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 4
            opacity: hsFormCard.bandLockedToSta ? 0.5 : 1.0

            Repeater {
                model: [
                    { id: "",   label: "Auto Band" },
                    { id: "bg", label: "2.4 GHz" },
                    { id: "a",  label: "5 GHz" }
                ]
                delegate: Rectangle {
                    id: bandChip
                    required property var modelData
                    readonly property bool locked: hsFormCard.bandLockedToSta
                    readonly property bool sel: locked
                        ? (modelData.id === WifiState.hotspotStaBand)
                        : (hsFormCard.panel.hotspotBand === modelData.id)
                    Layout.fillWidth: true
                    implicitHeight: 24
                    radius: Config.cornerRadius
                    color: sel ? Theme.warning : (bdM.containsMouse && !locked ? Theme.surface : "transparent")
                    border.width: 1
                    border.color: sel ? Theme.warning : Theme.outline_variant
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: "Hotspot band " + modelData.label

                    Text {
                        anchors.centerIn: parent
                        text: bandChip.modelData.label
                        font.family: Theme.fontFamily; font.pixelSize: hsFormCard.panel.fontSizeMicro; font.bold: bandChip.sel
                        color: bandChip.sel ? Theme.on_warning : Theme.foreground
                    }
                    MouseArea {
                        id: bdM
                        anchors.fill: parent
                        enabled: !bandChip.locked
                        hoverEnabled: !bandChip.locked
                        cursorShape: bandChip.locked ? Qt.ArrowCursor : Qt.PointingHandCursor
                        onClicked: hsFormCard.panel.hotspotBand = bandChip.modelData.id
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Item { Layout.fillWidth: true }

            Rectangle {
                implicitWidth: 64; implicitHeight: 26; radius: Config.cornerRadius
                color: hsCanM.containsMouse ? Theme.surface : "transparent"
                border.width: 1; border.color: Theme.outline_variant
                Accessible.role: Accessible.Button
                Accessible.name: "Cancel hotspot"
                Text { anchors.centerIn: parent; text: "Cancel"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.foreground }
                MouseArea { id: hsCanM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: hsFormCard.panel.cancelHotspotForm() }
            }

            Rectangle {
                id: startApBtn
                readonly property bool validPw: hsPwInput.text.length === 0 || hsPwInput.text.length >= 8
                readonly property bool canStart: hsSsidInput.text.trim().length > 0 && validPw
                implicitWidth: 82; implicitHeight: 26; radius: Config.cornerRadius
                opacity: canStart ? 1.0 : 0.5
                color: Theme.warning
                Accessible.role: Accessible.Button
                Accessible.name: "Start hotspot access point"
                Text { anchors.centerIn: parent; text: "Start AP"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true; color: Theme.on_warning }
                MouseArea { anchors.fill: parent; enabled: startApBtn.canStart; cursorShape: Qt.PointingHandCursor; onClicked: hsFormCard.panel.submitHotspot() }
            }
        }
    }
}
