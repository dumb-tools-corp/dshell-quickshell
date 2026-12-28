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
            visible: BluetoothPower.pairedDevices.length > 0
            title: "PAIRED DEVICES"
            detail: BluetoothPower.pairedDevices.length + " saved"
        }

        ColumnLayout {
            id: pairedList
            visible: BluetoothPower.pairedDevices.length > 0
            Layout.fillWidth: true
            spacing: 6

            Repeater {
                model: pairedModel

                delegate: Rectangle {
                    id: devRow
                    required property var modelData
                    readonly property var dev: modelData
                    readonly property string devAddr: dev ? String(dev.address || "") : ""
                    readonly property bool isConnected: !!dev && !!dev.connected
                    readonly property bool isConnecting: BluetoothPower.isDeviceConnecting(dev)
                    readonly property bool isDisconnecting: BluetoothPower.isDeviceDisconnecting(dev)
                    readonly property bool isBusy: BluetoothPower.isDeviceBusy(dev)
                    readonly property bool armedForget: !!dev && root.confirmForgetAddr === devAddr
                    readonly property bool rowHovered: devMouse.containsMouse || btnMouse.containsMouse || fgMouse.containsMouse
                    readonly property int batteryPct: isConnected ? BluetoothPower.batteryForDevice(dev) : -1
                    readonly property string activeCodec: isConnected ? BluetoothPower.activeCodecLabel(devAddr) : ""
                    readonly property string activeProfile: isConnected ? BluetoothPower.activeProfileFor(devAddr) : ""
                    readonly property var btProfiles: isConnected ? BluetoothPower.profilesForDevice(devAddr) : []
                    readonly property string batteryIconName: {
                        if (batteryPct < 0) return "";
                        if (batteryPct <= 34) return "battery-low";
                        if (batteryPct <= 74) return "battery-medium";
                        return "battery-full";
                    }

                    Layout.fillWidth: true
                    implicitHeight: devCardCol.implicitHeight + 16
                    radius: Config.cornerRadius
                    color: isConnected
                           ? Theme.alpha(Theme.primary, 0.10)
                           : (rowHovered ? Theme.surface_variant : "transparent")
                    border.color: isConnected ? Theme.alpha(Theme.primary, 0.4) : Theme.outline_variant
                    border.width: 1

                    MouseArea {
                        id: devMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.NoButton
                        z: 0
                    }

                    ColumnLayout {
                        id: devCardCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.leftMargin: 10
                        anchors.rightMargin: 8
                        anchors.topMargin: 8
                        spacing: 8
                        z: 1

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                Layout.preferredWidth: 20
                                horizontalAlignment: Text.AlignHCenter
                                text: Theme.icon(devRow.isConnected ? "󰂱" : "")
                                font.family: Theme.iconFontFor(devRow.isConnected ? "󰂱" : "")
                                font.pixelSize: Theme.fontSizeLarge
                                color: devRow.isConnected ? Theme.primary : Theme.color7
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 4

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Text {
                                        Layout.fillWidth: true
                                        text: devRow.dev ? (devRow.dev.name || devRow.devAddr) : ""
                                        elide: Text.ElideRight
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSmall
                                        font.bold: devRow.isConnected
                                        color: Theme.foreground
                                    }

                                    // Battery badge
                                    Rectangle {
                                        visible: devRow.batteryPct >= 0
                                        implicitWidth: battRow.implicitWidth + 10
                                        implicitHeight: 18
                                        radius: Config.cornerRadius
                                        color: devRow.batteryPct <= 15
                                               ? Theme.alpha(Theme.error, 0.16)
                                               : Theme.alpha(Theme.primary, 0.14)
                                        border.width: 1
                                        border.color: devRow.batteryPct <= 15
                                                      ? Theme.alpha(Theme.error, 0.5)
                                                      : Theme.alpha(Theme.primary, 0.4)

                                        Row {
                                            id: battRow
                                            anchors.centerIn: parent
                                            spacing: 3

                                            M3Icon {
                                                anchors.verticalCenter: parent.verticalCenter
                                                icon: devRow.batteryIconName
                                                size: Theme.sf(11)
                                                color: devRow.batteryPct <= 15 ? Theme.error : Theme.primary
                                            }
                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: devRow.batteryPct + "%"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.sf(9)
                                                font.bold: true
                                                color: devRow.batteryPct <= 15 ? Theme.error : Theme.primary
                                            }
                                        }
                                    }

                                    // Active codec chip
                                    Rectangle {
                                        visible: devRow.activeCodec.length > 0
                                        implicitWidth: codecRow.implicitWidth + 10
                                        implicitHeight: 18
                                        radius: Config.cornerRadius
                                        color: Theme.surfaceContainerHigh
                                        border.width: 1
                                        border.color: Theme.outline_variant

                                        Row {
                                            id: codecRow
                                            anchors.centerIn: parent
                                            spacing: 3

                                            M3Icon {
                                                anchors.verticalCenter: parent.verticalCenter
                                                icon: "headphones"
                                                size: Theme.sf(10)
                                                color: Theme.primary
                                            }
                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: devRow.activeCodec
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.sf(9)
                                                font.bold: true
                                                color: Theme.foreground
                                            }
                                        }
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: {
                                        if (!devRow.dev) return "";
                                        if (devRow.isConnecting) return "Connecting…";
                                        if (devRow.isDisconnecting) return "Disconnecting…";
                                        if (devRow.isBusy) return "Working…";
                                        if (devRow.armedForget) return "Click Forget again to remove";
                                        if (devRow.isConnected) return "Connected";
                                        return "Paired · " + devRow.devAddr;
                                    }
                                    elide: Text.ElideRight
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(10)
                                    color: devRow.armedForget ? Theme.error
                                         : (devRow.isConnected || devRow.isBusy ? Theme.primary : Theme.outline)
                                }
                            }

                            // Connect / Disconnect button
                            Rectangle {
                                implicitWidth: 74
                                implicitHeight: 24
                                radius: Config.cornerRadius
                                opacity: devRow.isBusy ? 0.7 : 1.0
                                Accessible.role: Accessible.Button
                                Accessible.name: (devRow.isConnected ? "Disconnect " : "Connect ") + (devRow.dev ? (devRow.dev.name || devRow.devAddr) : "")
                                color: (!devRow.isBusy && btnMouse.containsMouse)
                                       ? (devRow.isConnected ? Theme.error : Theme.primary)
                                       : Theme.surface
                                border.color: Theme.outline_variant
                                border.width: 1

                                Behavior on opacity { NumberAnimation { duration: Theme.motionFastEffectsDuration } }
                                Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

                                Text {
                                    anchors.centerIn: parent
                                    visible: !devRow.isBusy
                                    text: devRow.isConnected ? "Disconnect" : "Connect"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                                    font.bold: true
                                    color: (!devRow.isBusy && btnMouse.containsMouse)
                                           ? (devRow.isConnected ? Theme.on_error : Theme.on_primary)
                                           : (devRow.isConnected ? Theme.error : Theme.foreground)
                                }

                                M3CircularProgress {
                                    anchors.centerIn: parent
                                    visible: devRow.isBusy
                                    indeterminate: true
                                    size: 16
                                    strokeWidth: 2
                                    accentColor: devRow.isConnected ? Theme.error : Theme.primary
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
                                        if (devRow.isConnected) BluetoothPower.disconnectDevice(devRow.dev);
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
                                Accessible.name: (devRow.armedForget ? "Confirm forget " : "Forget ") + (devRow.dev ? (devRow.dev.name || devRow.devAddr) : "")
                                color: devRow.armedForget ? Theme.error
                                     : (fgMouse.containsMouse ? Theme.alpha(Theme.error, 0.18) : "transparent")
                                border.width: 1
                                border.color: devRow.armedForget ? Theme.error : Theme.outline_variant

                                Text {
                                    anchors.centerIn: parent
                                    text: devRow.armedForget ? "Forget" : Theme.icon("trash-2")
                                    font.family: devRow.armedForget ? Theme.fontFamily : Theme.iconFontFor("trash-2")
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
                                            root.confirmForgetAddr = devRow.devAddr;
                                            forgetConfirmTimer.restart();
                                        }
                                    }
                                }
                            }
                        }

                        // Per-device Profile / Codec switcher dropdown on connected audio devices
                        RowLayout {
                            visible: devRow.isConnected && devRow.btProfiles.length > 0
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                text: "Codec / Profile"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(9)
                                font.bold: true
                                color: Theme.on_surface_variant
                            }

                            M3Dropdown {
                                fillWidth: true
                                controlHeight: 26
                                icon: "tune"
                                placeholder: "Select audio profile"
                                accessibleName: "Audio codec and profile for " + (devRow.dev ? (devRow.dev.name || devRow.devAddr) : "Bluetooth device")
                                options: devRow.btProfiles
                                currentValue: devRow.activeProfile
                                onSelected: (profName) => BluetoothPower.setBluetoothCardProfile(devRow.devAddr, String(profName))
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
