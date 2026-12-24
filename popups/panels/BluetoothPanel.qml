import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Reusable Bluetooth panel shared by BluetoothPopup (bar) and SettingsPopup (Control Center):
// separates Paired vs. Nearby devices with Pair/Forget actions and
// headset audio profile switching (A2DP Hi-Fi vs. HFP Mic).
ColumnLayout {
    id: root

    property bool showBack: false
    property bool embeddedInSettings: false
    property bool active: false
    signal backClicked()

    property string confirmForgetAddr: ""

    spacing: 12

    ScriptModel {
        id: pairedModel
        values: BluetoothPower.pairedDevices
    }

    ScriptModel {
        id: nearbyModel
        values: BluetoothPower.nearbyDevices.slice(0, 8)
    }

    Timer {
        id: forgetConfirmTimer
        interval: 3200
        repeat: false
        onTriggered: root.confirmForgetAddr = ""
    }

    onActiveChanged: {
        if (active) {
            root.confirmForgetAddr = "";
            BluetoothPower.refreshAudioProfiles();
        } else if (BluetoothPower.discovering) {
            BluetoothPower.setDiscovering(false);
        }
    }
    Component.onCompleted: if (active) BluetoothPower.refreshAudioProfiles()
    Component.onDestruction: {
        if (BluetoothPower.discovering) BluetoothPower.setDiscovering(false);
    }

    PanelHeader {
        visible: !root.embeddedInSettings
        showBack: root.showBack
        glyph: "󰂯"
        title: "Bluetooth"
        subtitle: BluetoothPower.hasConnectedDevice ? BluetoothPower.subtitle : ""
        onBackClicked: root.backClicked()

        M3LoadingIndicator {
            visible: BluetoothPower.enabled && BluetoothPower.discovering
            running: BluetoothPower.discovering
            indicatorSize: 20
        }

        IconButton {
            visible: BluetoothPower.enabled
            glyph: "󰑐"
            accessibleName: "Scan for Bluetooth devices"
            active: BluetoothPower.discovering
            onClicked: BluetoothPower.toggleDiscovery()
        }

        ToggleSwitch {
            checked: BluetoothPower.enabled
            interactive: !!BluetoothPower.adapter
            Accessible.name: "Toggle Bluetooth"
            onToggled: BluetoothPower.toggle()
        }
    }

    Divider { visible: !root.embeddedInSettings }

    M3ListItem {
        visible: root.embeddedInSettings
        position: "single"
        leadingIcon: "󰂯"
        leadingIconBadge: true
        selected: BluetoothPower.enabled && BluetoothPower.hasConnectedDevice
        headline: "Bluetooth"
        supportingText: BluetoothPower.enabled
            ? (BluetoothPower.hasConnectedDevice ? BluetoothPower.subtitle : (BluetoothPower.discovering ? "Scanning for nearby devices…" : "Visible and ready to pair"))
            : "Turned off"

        M3LoadingIndicator {
            visible: BluetoothPower.enabled && BluetoothPower.discovering
            running: BluetoothPower.discovering
            indicatorSize: 20
        }

        IconButton {
            visible: BluetoothPower.enabled
            glyph: "󰑐"
            accessibleName: "Scan for Bluetooth devices"
            active: BluetoothPower.discovering
            onClicked: BluetoothPower.toggleDiscovery()
        }

        ToggleSwitch {
            checked: BluetoothPower.enabled
            interactive: !!BluetoothPower.adapter
            Accessible.name: "Toggle Bluetooth"
            onToggled: BluetoothPower.toggle()
        }
    }

    EmptyState {
        visible: !BluetoothPower.enabled
        glyph: "󰂲"
        title: BluetoothPower.adapter ? "Bluetooth is off" : "No Bluetooth adapter found"
        subtitle: BluetoothPower.adapter ? "Turn it on to manage or pair devices" : ""
    }

    ColumnLayout {
        Layout.fillWidth: true
        visible: BluetoothPower.enabled
        spacing: 10

        // ---- Active Pairing Request Banner ----
        Rectangle {
            visible: BluetoothPower.pairingRequest !== null
            Layout.fillWidth: true
            implicitHeight: 38
            radius: Config.cornerRadius
            color: Theme.alpha(Theme.primary, 0.14)
            border.width: 1
            border.color: Theme.alpha(Theme.primary, 0.55)

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 8
                spacing: 8

                Text {
                    text: Theme.icon("󰂯")
                    font.family: Theme.iconFontFor("󰂯")
                    font.pixelSize: Theme.fontSizeLarge
                    color: Theme.primary
                }
                Text {
                    Layout.fillWidth: true
                    text: BluetoothPower.pairingRequest
                          ? ("Pairing with " + (BluetoothPower.pairingRequest.device || "device") + "…")
                          : ""
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                    color: Theme.foreground
                }
                Rectangle {
                    implicitWidth: 50
                    implicitHeight: 22
                    radius: Config.cornerRadius
                    Accessible.role: Accessible.Button
                    Accessible.name: "Cancel Bluetooth pairing"
                    color: cancelPairM.containsMouse ? Theme.error : Theme.surface
                    border.width: 1
                    border.color: Theme.outline_variant
                    Text {
                        anchors.centerIn: parent
                        text: "Cancel"
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                        color: cancelPairM.containsMouse ? Theme.on_error : Theme.foreground
                    }
                    MouseArea {
                        id: cancelPairM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: BluetoothPower.cancelPairing()
                    }
                }
            }
        }

        // ---- Connected Headset Audio Profile Switcher (A2DP vs. HFP) ----
        Rectangle {
            visible: BluetoothPower.hasConnectedDevice && BluetoothPower.audioProfiles.length >= 2
            Layout.fillWidth: true
            implicitHeight: profCol.implicitHeight + 16
            radius: Config.cornerRadius
            color: Theme.surface_variant
            border.width: 1
            border.color: Theme.alpha(Theme.primary, 0.35)

            ColumnLayout {
                id: profCol
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                anchors.margins: 8
                spacing: 6

                SectionLabel {
                    title: "AUDIO PROFILE"
                    detail: BluetoothPower.connectedDevice ? (BluetoothPower.connectedDevice.name || "") : ""
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: 4

                    Repeater {
                        model: BluetoothPower.audioProfiles
                        delegate: Rectangle {
                            id: profChip
                            required property var modelData
                            width: profLbl.implicitWidth + 14
                            height: 24
                            radius: Config.cornerRadius
                            color: modelData.active ? Theme.primary : (pfM.containsMouse ? Theme.surface : "transparent")
                            border.width: 1
                            border.color: modelData.active ? Theme.primary : Theme.outline_variant

                            Text {
                                id: profLbl
                                anchors.centerIn: parent
                                text: profChip.modelData.label
                                font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10); font.bold: profChip.modelData.active
                                color: profChip.modelData.active ? Theme.on_primary : Theme.foreground
                            }

                            MouseArea {
                                id: pfM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: BluetoothPower.setAudioProfile(profChip.modelData.name)
                            }
                        }
                    }
                }
            }
        }

        // ---- PAIRED DEVICES ----
        SectionLabel {
            visible: pairedList.count > 0
            title: "PAIRED DEVICES"
            detail: pairedList.count + " saved"
        }

        ListView {
            id: pairedList
            visible: count > 0
            Layout.fillWidth: true
            Layout.preferredHeight: count > 0 ? (count * 54 + (count - 1) * 4) : 0
            spacing: 4
            clip: true
            interactive: false
            boundsBehavior: Flickable.StopAtBounds
            model: pairedModel

            delegate: Rectangle {
                id: devRow
                required property var modelData
                readonly property var dev: modelData
                readonly property bool isConnecting: BluetoothPower.isDeviceConnecting(dev)
                readonly property bool isDisconnecting: BluetoothPower.isDeviceDisconnecting(dev)
                readonly property bool isBusy: BluetoothPower.isDeviceBusy(dev)
                readonly property bool armedForget: !!dev && root.confirmForgetAddr === dev.address
                readonly property bool rowHovered: devMouse.containsMouse || btnMouse.containsMouse || fgMouse.containsMouse

                width: pairedList.width
                height: 54
                radius: Config.cornerRadius
                color: dev && dev.connected
                       ? Theme.alpha(Theme.primary, 0.10)
                       : (rowHovered ? Theme.surface_variant : "transparent")
                border.color: dev && dev.connected ? Theme.alpha(Theme.primary, 0.4) : Theme.outline_variant
                border.width: 1

                MouseArea {
                    id: devMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.NoButton
                    z: 0
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 8
                    spacing: 8
                    z: 1

                    Text {
                        Layout.preferredWidth: 20
                        horizontalAlignment: Text.AlignHCenter
                        text: Theme.icon((devRow.dev && devRow.dev.connected) ? "󰂱" : "")
                        font.family: Theme.iconFontFor((devRow.dev && devRow.dev.connected) ? "󰂱" : "")
                        font.pixelSize: Theme.fontSizeLarge
                        color: (devRow.dev && devRow.dev.connected) ? Theme.primary : Theme.color7
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Text {
                            Layout.fillWidth: true
                            text: devRow.dev ? (devRow.dev.name || devRow.dev.address) : ""
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.bold: !!devRow.dev && devRow.dev.connected
                            color: Theme.foreground
                        }

                        Text {
                            Layout.fillWidth: true
                            text: {
                                if (!devRow.dev) return "";
                                if (devRow.isConnecting) return "Connecting…";
                                if (devRow.isDisconnecting) return "Disconnecting…";
                                if (devRow.isBusy) return "Working…";
                                if (devRow.armedForget) return "Click Forget again to remove";
                                if (devRow.dev.connected) {
                                    return devRow.dev.batteryAvailable
                                           ? ("Connected · " + Math.round(devRow.dev.battery * 100) + "%")
                                           : "Connected";
                                }
                                return "Paired · " + devRow.dev.address;
                            }
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            color: devRow.armedForget ? Theme.error
                                 : ((devRow.dev && devRow.dev.connected) || devRow.isBusy ? Theme.primary : Theme.outline)
                        }
                    }

                    // Connect / Disconnect button
                    Rectangle {
                        implicitWidth: 74
                        implicitHeight: 24
                        radius: Config.cornerRadius
                        opacity: devRow.isBusy ? 0.7 : 1.0
                        Accessible.role: Accessible.Button
                        Accessible.name: ((devRow.dev && devRow.dev.connected) ? "Disconnect " : "Connect ") + (devRow.dev ? (devRow.dev.name || devRow.dev.address) : "")
                        color: (!devRow.isBusy && btnMouse.containsMouse)
                               ? ((devRow.dev && devRow.dev.connected) ? Theme.error : Theme.primary)
                               : Theme.surface
                        border.color: Theme.outline_variant
                        border.width: 1

                        Behavior on opacity { NumberAnimation { duration: Theme.motionFastEffectsDuration } }
                        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

                        Text {
                            anchors.centerIn: parent
                            visible: !devRow.isBusy
                            text: (devRow.dev && devRow.dev.connected) ? "Disconnect" : "Connect"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                            font.bold: true
                            color: (!devRow.isBusy && btnMouse.containsMouse)
                                   ? ((devRow.dev && devRow.dev.connected) ? Theme.on_error : Theme.on_primary)
                                   : ((devRow.dev && devRow.dev.connected) ? Theme.error : Theme.foreground)
                        }

                        M3CircularProgress {
                            anchors.centerIn: parent
                            visible: devRow.isBusy
                            indeterminate: true
                            size: 16
                            strokeWidth: 2
                            accentColor: (devRow.dev && devRow.dev.connected) ? Theme.error : Theme.primary
                            trackColor: Theme.alpha(Theme.on_surface_variant, 0.22)
                        }

                        MouseArea {
                            id: btnMouse
                            anchors.fill: parent
                            enabled: !devRow.isBusy
                            hoverEnabled: true
                            cursorShape: devRow.isBusy ? Qt.BusyCursor : Qt.PointingHandCursor
                            onClicked: {
                                if (!devRow.dev || devRow.isBusy) return;
                                if (devRow.dev.connected) BluetoothPower.disconnectDevice(devRow.dev);
                                else BluetoothPower.connectDevice(devRow.dev);
                            }
                        }
                    }

                    // Forget / Remove device button (2-click safety confirm)
                    Rectangle {
                        implicitWidth: devRow.armedForget ? 50 : 24
                        implicitHeight: 24
                        radius: Config.cornerRadius
                        opacity: devRow.isBusy ? 0.5 : 1.0
                        Accessible.role: Accessible.Button
                        Accessible.name: (devRow.armedForget ? "Confirm forget " : "Forget ") + (devRow.dev ? (devRow.dev.name || devRow.dev.address) : "")
                        color: devRow.armedForget ? Theme.error
                             : (fgMouse.containsMouse ? Theme.alpha(Theme.error, 0.18) : "transparent")
                        border.width: 1
                        border.color: devRow.armedForget ? Theme.error : Theme.outline_variant

                        Text {
                            anchors.centerIn: parent
                            text: devRow.armedForget ? "Forget" : "󰆴"
                            font.family: Theme.fontFamily
                            font.pixelSize: devRow.armedForget ? Math.max(9, Math.round(9 * Config.fontScale)) : Math.max(12, Math.round(14 * Config.fontScale))
                            font.bold: devRow.armedForget
                            color: devRow.armedForget ? Theme.on_error
                                 : (fgMouse.containsMouse ? Theme.error : Theme.on_surface_variant)
                        }

                        MouseArea {
                            id: fgMouse
                            anchors.fill: parent
                            enabled: !devRow.isBusy
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!devRow.dev || devRow.isBusy) return;
                                if (devRow.armedForget) {
                                    root.confirmForgetAddr = "";
                                    forgetConfirmTimer.stop();
                                    BluetoothPower.forgetDevice(devRow.dev);
                                } else {
                                    root.confirmForgetAddr = String(devRow.dev.address || "");
                                    forgetConfirmTimer.restart();
                                }
                            }
                        }
                    }
                }
            }
        }

        // ---- NEARBY / UNPAIRED DEVICES ----
        SectionLabel {
            visible: BluetoothPower.discovering || nearbyList.count > 0
            title: "NEARBY DEVICES"
            detail: BluetoothPower.discovering ? "Scanning…" : (BluetoothPower.nearbyDevices.length + " found")
            detailColor: BluetoothPower.discovering ? Theme.primary : Theme.outline
        }

        ListView {
            id: nearbyList
            visible: count > 0
            Layout.fillWidth: true
            Layout.preferredHeight: count > 0 ? (count * 46 + (count - 1) * 4) : 0
            spacing: 4
            clip: true
            interactive: false
            boundsBehavior: Flickable.StopAtBounds
            model: nearbyModel

            delegate: Rectangle {
                id: nearRow
                required property var modelData
                readonly property var dev: modelData
                readonly property bool isBusy: BluetoothPower.isDeviceBusy(dev)
                readonly property bool rowHovered: nearMouse.containsMouse || pairM.containsMouse

                width: nearbyList.width
                height: 46
                radius: Config.cornerRadius
                color: rowHovered ? Theme.surface_variant : "transparent"
                border.width: 1
                border.color: Theme.outline_variant

                MouseArea {
                    id: nearMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.NoButton
                    z: 0
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 8
                    spacing: 8
                    z: 1

                    Text {
                        Layout.preferredWidth: 20
                        horizontalAlignment: Text.AlignHCenter
                        text: Theme.icon("󰂰")
                        font.family: Theme.iconFontFor("󰂰"); font.pixelSize: Theme.sf(14)
                        color: Theme.outline
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        Text {
                            Layout.fillWidth: true
                            text: nearRow.dev ? (nearRow.dev.name || nearRow.dev.address) : ""
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                            color: Theme.foreground
                        }
                        Text {
                            Layout.fillWidth: true
                            text: nearRow.isBusy ? "Pairing…" : (nearRow.dev ? nearRow.dev.address : "")
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10)
                            color: nearRow.isBusy ? Theme.primary : Theme.outline
                        }
                    }

                    Rectangle {
                        implicitWidth: 56; implicitHeight: 24; radius: Config.cornerRadius
                        opacity: nearRow.isBusy ? 0.7 : 1.0
                        Accessible.role: Accessible.Button
                        Accessible.name: "Pair " + (nearRow.dev ? (nearRow.dev.name || nearRow.dev.address) : "")
                        color: (!nearRow.isBusy && pairM.containsMouse) ? Theme.primary : Theme.surface
                        border.width: 1; border.color: (!nearRow.isBusy && pairM.containsMouse) ? Theme.primary : Theme.outline_variant
                        Text {
                            anchors.centerIn: parent
                            visible: !nearRow.isBusy
                            text: "Pair"
                            font.family: Theme.fontFamily; font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale)); font.bold: true
                            color: (!nearRow.isBusy && pairM.containsMouse) ? Theme.on_primary : Theme.foreground
                        }
                        M3CircularProgress {
                            anchors.centerIn: parent
                            visible: nearRow.isBusy
                            indeterminate: true
                            size: 16
                            strokeWidth: 2
                            accentColor: Theme.primary
                            trackColor: Theme.alpha(Theme.on_surface_variant, 0.22)
                        }
                        MouseArea {
                            id: pairM
                            anchors.fill: parent
                            enabled: !nearRow.isBusy
                            hoverEnabled: true
                            cursorShape: nearRow.isBusy ? Qt.BusyCursor : Qt.PointingHandCursor
                            onClicked: if (nearRow.dev && !nearRow.isBusy) BluetoothPower.pairDevice(nearRow.dev)
                        }
                    }
                }
            }
        }

        Text {
            Layout.fillWidth: true
            visible: BluetoothPower.pairedDevices.length === 0 && BluetoothPower.nearbyDevices.length === 0
            horizontalAlignment: Text.AlignHCenter
            text: BluetoothPower.discovering
                  ? "Scanning for nearby Bluetooth devices…"
                  : "No devices yet. Press scan to discover nearby devices."
            wrapMode: Text.WordWrap
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.on_surface_variant
        }
    }
}
