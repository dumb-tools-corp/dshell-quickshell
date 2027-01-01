import QtQuick
import QtQuick.Layouts
import "../.."
import ".."

// Collapsible Active Hotspot Settings Drawer (extracted from WifiHotspotCard.qml).
ColumnLayout {
    id: drawer

    required property var panel
    readonly property var root: drawer.panel
    property alias hsEditSsidField: hsEditSsidField
    property alias hsEditPwField: hsEditPwField
    function resetEye() { hsEditEyeBtn.checked = false; }

    readonly property bool editConcurrentChoice: WifiState.isConnected && WifiState.hotspotSupportsConcurrent && root.hotspotKeepWifi
    readonly property bool editBandLockedToSta: editConcurrentChoice && WifiState.hotspotSameChannelOnly

    visible: root.hotspotSettingsOpen
    Layout.fillWidth: true
    spacing: 8

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 1
        color: Theme.alpha(Theme.primary, 0.35)
    }

    Text {
        Layout.fillWidth: true
        text: "Hotspot Settings"
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        font.bold: true
        color: Theme.primary
    }

    // Concurrent virtual AP toggle when upstream Wi-Fi is connected
    Rectangle {
        visible: WifiState.isConnected && WifiState.hotspotSupportsConcurrent
        Layout.fillWidth: true
        implicitHeight: hsEditConcRow.implicitHeight + 12
        radius: Theme.shapeSmall
        color: root.hotspotKeepWifi ? Theme.alpha(Theme.primary, 0.10) : Theme.surface
        border.width: 1
        border.color: root.hotspotKeepWifi ? Theme.alpha(Theme.primary, 0.45) : Theme.outline_variant

        RowLayout {
            id: hsEditConcRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 8
            anchors.rightMargin: 8
            spacing: 8

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    Layout.fillWidth: true
                    text: "Keep Wi-Fi connected (virtual AP)"
                    wrapMode: Text.WordWrap
                    font.family: Theme.fontFamily
                    font.pixelSize: root.fontSizeMicro
                    font.bold: true
                    color: Theme.foreground
                }

                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    text: root.hotspotKeepWifi
                        ? ("Shares " + WifiState.ssid + " via ap0")
                        : ("Disconnects " + WifiState.ssid + " (exclusive AP)")
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.max(8, root.fontSizeMicro - 1)
                    color: Theme.on_surface_variant
                }
            }

            BaseSwitch {
                checked: root.hotspotKeepWifi
                Accessible.role: Accessible.CheckBox
                Accessible.name: "Keep Wi-Fi connected while hotspot runs"
                onToggled: root.hotspotKeepWifi = !root.hotspotKeepWifi
            }
        }
    }

    // SSID input
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 30
        radius: Theme.shapeSmall
        color: Theme.surface
        border.width: 1
        border.color: hsEditSsidField.activeFocus ? Theme.primary : Theme.outline_variant

        TextInput {
            id: hsEditSsidField
            anchors.fill: parent
            anchors.leftMargin: 8; anchors.rightMargin: 8
            verticalAlignment: TextInput.AlignVCenter
            clip: true; selectByMouse: true
            font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall + 1
            color: Theme.foreground
            selectionColor: Theme.primary; selectedTextColor: Theme.on_primary
            Accessible.role: Accessible.EditableText
            Accessible.name: "Edit hotspot SSID"
            onAccepted: hsEditPwField.forceActiveFocus()
            Keys.onEscapePressed: root.cancelHotspotForm()
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left; anchors.leftMargin: 8
            visible: hsEditSsidField.text.length === 0
            text: "Hotspot name (SSID)"
            font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall + 1
            color: Theme.outline
        }
    }

    // Password input with eye toggle + copy
    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 30
            radius: Theme.shapeSmall
            color: Theme.surface
            border.width: 1
            border.color: hsEditPwField.activeFocus ? Theme.primary : Theme.outline_variant

            TextInput {
                id: hsEditPwField
                anchors.fill: parent
                anchors.leftMargin: 8; anchors.rightMargin: 8
                verticalAlignment: TextInput.AlignVCenter
                clip: true; selectByMouse: true
                font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall + 1
                color: Theme.foreground
                selectionColor: Theme.primary; selectedTextColor: Theme.on_primary
                echoMode: hsEditEyeBtn.checked ? TextInput.Normal : TextInput.Password
                Accessible.role: Accessible.EditableText
                Accessible.name: "Edit hotspot password"
                onAccepted: root.submitHotspotSettings()
                Keys.onEscapePressed: root.cancelHotspotForm()
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left; anchors.leftMargin: 8
                visible: hsEditPwField.text.length === 0
                text: "Password (8+ chars, blank to regenerate)"
                font.family: Theme.fontFamily; font.pixelSize: root.fontSizeMicro
                color: Theme.outline
            }
        }

        BaseIconButton {
            id: hsEditEyeBtn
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

    // Band selector (Auto / 2.4 GHz / 5 GHz)
    RowLayout {
        Layout.fillWidth: true
        spacing: 4
        opacity: drawer.editBandLockedToSta ? 0.5 : 1.0

        Repeater {
            model: [
                { id: "",   label: "Auto Band" },
                { id: "bg", label: "2.4 GHz" },
                { id: "a",  label: "5 GHz" }
            ]
            delegate: Rectangle {
                id: editBandChip
                required property var modelData
                readonly property bool locked: drawer.editBandLockedToSta
                readonly property bool sel: locked
                    ? (modelData.id === (WifiState.hotspotBand || WifiState.hotspotStaBand))
                    : (root.hotspotBand === modelData.id)
                Layout.fillWidth: true
                implicitHeight: 24
                radius: Theme.shapeSmall
                color: sel ? Theme.primary : (ebdM.containsMouse && !locked ? Theme.surface : "transparent")
                border.width: 1
                border.color: sel ? Theme.primary : Theme.outline_variant
                Accessible.role: Accessible.RadioButton
                Accessible.name: "Hotspot band " + modelData.label

                Text {
                    anchors.centerIn: parent
                    text: editBandChip.modelData.label
                    font.family: Theme.fontFamily; font.pixelSize: root.fontSizeMicro; font.bold: editBandChip.sel
                    color: editBandChip.sel ? Theme.on_primary : Theme.foreground
                }
                MouseArea {
                    id: ebdM
                    anchors.fill: parent
                    enabled: !editBandChip.locked
                    hoverEnabled: !editBandChip.locked
                    cursorShape: editBandChip.locked ? Qt.ArrowCursor : Qt.PointingHandCursor
                    onClicked: root.hotspotBand = editBandChip.modelData.id
                }
            }
        }
    }

    Text {
        visible: drawer.editBandLockedToSta
        Layout.fillWidth: true
        text: "Band follows upstream Wi-Fi (" + (WifiState.hotspotActiveChannelInfo || WifiState.hotspotChannelInfo || "same-channel") + ")"
        font.family: Theme.fontFamily
        font.pixelSize: Math.max(8, root.fontSizeMicro - 1)
        color: Theme.outline
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        Item { Layout.fillWidth: true }

        Rectangle {
            implicitWidth: 64; implicitHeight: 26; radius: Theme.shapeSmall
            color: hsEditCanM.containsMouse ? Theme.surface : "transparent"
            border.width: 1; border.color: Theme.outline_variant
            Accessible.role: Accessible.Button
            Accessible.name: "Cancel hotspot settings"
            Text { anchors.centerIn: parent; text: "Cancel"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.foreground }
            MouseArea { id: hsEditCanM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.cancelHotspotForm() }
        }

        Rectangle {
            id: applyHsBtn
            readonly property bool validPw: hsEditPwField.text.length === 0 || hsEditPwField.text.length >= 8
            readonly property bool canApply: !WifiState.hotspotBusy && hsEditSsidField.text.trim().length > 0 && validPw
            implicitWidth: 112; implicitHeight: 26; radius: Theme.shapeSmall
            opacity: canApply ? 1.0 : 0.5
            color: Theme.primary
            Accessible.role: Accessible.Button
            Accessible.name: "Apply hotspot settings and restart"
            Text {
                anchors.centerIn: parent
                text: WifiState.hotspotBusy ? "Applying…" : "Apply & Restart"
                font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true; color: Theme.on_primary
            }
            MouseArea { anchors.fill: parent; enabled: applyHsBtn.canApply; cursorShape: Qt.PointingHandCursor; onClicked: root.submitHotspotSettings() }
        }
    }
}
