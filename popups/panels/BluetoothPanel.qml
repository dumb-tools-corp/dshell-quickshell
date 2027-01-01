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
        values: BluetoothPower.nearbyDevices.slice(0, 6)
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
        glyph: "bluetooth"
        title: "Bluetooth"
        subtitle: BluetoothPower.hasConnectedDevice ? BluetoothPower.subtitle : ""
        onBackClicked: root.backClicked()

        BaseLoadingIndicator {
            visible: BluetoothPower.enabled && BluetoothPower.discovering
            running: BluetoothPower.discovering
            indicatorSize: 20
        }

        BaseIconButton {
            visible: BluetoothPower.enabled
            variant: "standard"
            buttonSize: 28
            iconSize: Theme.sf(14)
            icon: "refresh-cw"
            checkable: true
            checked: BluetoothPower.discovering
            accessibleName: "Scan for Bluetooth devices"
            onClicked: BluetoothPower.toggleDiscovery()
        }

        BaseSwitch {
            checked: BluetoothPower.enabled
            interactive: !!BluetoothPower.adapter
            Accessible.name: "Toggle Bluetooth"
            onToggled: BluetoothPower.toggle()
        }
    }

    BaseDivider { visible: !root.embeddedInSettings }

    BaseListItem {
        visible: root.embeddedInSettings
        position: "single"
        leadingIcon: "bluetooth"
        leadingIconBadge: true
        selected: BluetoothPower.enabled && BluetoothPower.hasConnectedDevice
        headline: "Bluetooth"
        supportingText: BluetoothPower.enabled
            ? (BluetoothPower.hasConnectedDevice ? BluetoothPower.subtitle : (BluetoothPower.discovering ? "Scanning for nearby devices…" : "Visible and ready to pair"))
            : "Turned off"

        BaseLoadingIndicator {
            visible: BluetoothPower.enabled && BluetoothPower.discovering
            running: BluetoothPower.discovering
            indicatorSize: 20
        }

        BaseIconButton {
            visible: BluetoothPower.enabled
            variant: "standard"
            buttonSize: 28
            iconSize: Theme.sf(14)
            icon: "refresh-cw"
            checkable: true
            checked: BluetoothPower.discovering
            accessibleName: "Scan for Bluetooth devices"
            onClicked: BluetoothPower.toggleDiscovery()
        }

        BaseSwitch {
            checked: BluetoothPower.enabled
            interactive: !!BluetoothPower.adapter
            Accessible.name: "Toggle Bluetooth"
            onToggled: BluetoothPower.toggle()
        }
    }

    BaseEmptyState {
        visible: !BluetoothPower.enabled
        icon: "bluetooth-off"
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
            implicitHeight: 40
            radius: Theme.cardRadius
            color: Theme.alpha(Theme.primary, 0.12)
            border.width: 1
            border.color: Theme.alpha(Theme.primary, 0.35)

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 8
                spacing: 8

                BaseIcon {
                    icon: "bluetooth"
                    size: Theme.sf(16)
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
                    font.weight: Font.DemiBold
                    color: Theme.fg1
                }
                Rectangle {
                    implicitWidth: 56
                    implicitHeight: 26
                    radius: Theme.controlRadius
                    Accessible.role: Accessible.Button
                    Accessible.name: "Cancel Bluetooth pairing"
                    color: cancelPairM.containsMouse ? Theme.alpha(Theme.error, 0.18) : Theme.alpha(Theme.fg1, Theme.isDark ? 0.08 : 0.06)
                    Behavior on color { ColorAnimation { duration: Theme.durationFaster } }
                    Text {
                        anchors.centerIn: parent
                        text: "Cancel"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(11)
                        font.weight: Font.Medium
                        color: cancelPairM.containsMouse ? Theme.error : Theme.fg1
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

        // ---- PAIRED DEVICES ----
        BaseSectionLabel {
            visible: BluetoothPower.pairedDevices.length > 0
            title: "Paired Devices"
            detail: BluetoothPower.pairedDevices.length + " saved"
        }

        ColumnLayout {
            id: pairedList
            visible: BluetoothPower.pairedDevices.length > 0
            Layout.fillWidth: true
            spacing: 8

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
                    readonly property int batteryPct: isConnected ? BluetoothPower.batteryForDevice(dev) : -1
                    readonly property var btProfiles: isConnected ? BluetoothPower.profilesForDevice(devAddr) : []
                    readonly property string batteryIconName: {
                        if (batteryPct < 0) return "";
                        if (batteryPct <= 34) return "battery-low";
                        if (batteryPct <= 74) return "battery-medium";
                        return "battery-full";
                    }
                    readonly property color batteryAccent: {
                        if (batteryPct <= 15) return Theme.error;
                        if (batteryPct <= 30) return Theme.warning;
                        return Theme.primary;
                    }

                    Layout.fillWidth: true
                    implicitHeight: devCardCol.implicitHeight + 24
                    radius: Theme.cardRadius
                    color: Theme.cardBg
                    border.color: isConnected ? Theme.alpha(Theme.primary, 0.35) : Theme.stroke2
                    border.width: 1

                    Behavior on color { ColorAnimation { duration: Theme.durationFaster } }
                    Behavior on border.color { ColorAnimation { duration: Theme.durationFaster } }

                    ColumnLayout {
                        id: devCardCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 12
                        spacing: 10

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            Rectangle {
                                Layout.preferredWidth: 38
                                Layout.preferredHeight: 38
                                Layout.alignment: Qt.AlignVCenter
                                radius: Theme.controlRadius
                                color: devRow.isConnected
                                       ? Theme.alpha(Theme.primary, Theme.isDark ? 0.16 : 0.12)
                                       : Theme.alpha(Theme.fg1, Theme.isDark ? 0.06 : 0.05)

                                BaseIcon {
                                    anchors.centerIn: parent
                                    icon: BluetoothPower.deviceIcon(devRow.dev)
                                    size: Theme.sf(18)
                                    color: devRow.isConnected ? Theme.primary : Theme.fg2
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                spacing: 3

                                Text {
                                    Layout.fillWidth: true
                                    text: devRow.dev ? (devRow.dev.name || devRow.devAddr) : ""
                                    elide: Text.ElideRight
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSize
                                    font.weight: Font.DemiBold
                                    color: Theme.fg1
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 5

                                    Rectangle {
                                        visible: devRow.isConnected && !devRow.isBusy && !devRow.armedForget
                                        Layout.preferredWidth: 6
                                        Layout.preferredHeight: 6
                                        Layout.alignment: Qt.AlignVCenter
                                        radius: Theme.windowRounding
                                        color: Theme.success
                                    }

                                    Text {
                                        Layout.alignment: Qt.AlignVCenter
                                        text: {
                                            if (!devRow.dev) return "";
                                            if (devRow.isConnecting) return "Connecting…";
                                            if (devRow.isDisconnecting) return "Disconnecting…";
                                            if (devRow.isBusy) return "Working…";
                                            if (devRow.armedForget) return "Click Forget to remove";
                                            if (devRow.isConnected) return "Connected";
                                            return "Paired";
                                        }
                                        elide: Text.ElideRight
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.sf(10)
                                        color: devRow.armedForget ? Theme.error
                                             : (devRow.isBusy ? Theme.primary
                                                : (devRow.isConnected ? Theme.fg2 : Theme.fg3))
                                    }

                                    Text {
                                        visible: devRow.isConnected && !devRow.isBusy && !devRow.armedForget && devRow.batteryPct >= 0
                                        Layout.alignment: Qt.AlignVCenter
                                        text: "·"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.sf(10)
                                        color: Theme.fg4
                                    }

                                    BaseIcon {
                                        visible: devRow.isConnected && !devRow.isBusy && !devRow.armedForget && devRow.batteryPct >= 0
                                        Layout.alignment: Qt.AlignVCenter
                                        icon: devRow.batteryIconName
                                        size: Theme.sf(11)
                                        color: devRow.batteryPct <= 30 ? devRow.batteryAccent : Theme.fg3
                                    }

                                    Text {
                                        visible: devRow.isConnected && !devRow.isBusy && !devRow.armedForget && devRow.batteryPct >= 0
                                        Layout.alignment: Qt.AlignVCenter
                                        text: devRow.batteryPct + "%"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.sf(10)
                                        font.weight: devRow.batteryPct <= 30 ? Font.DemiBold : Font.Normal
                                        color: devRow.batteryPct <= 30 ? devRow.batteryAccent : Theme.fg3
                                    }

                                    Item { Layout.fillWidth: true }
                                }
                            }

                            // Borderless Connect / Disconnect button
                            Rectangle {
                                id: connBtn
                                readonly property bool hovered: btnMouse.containsMouse && !devRow.isBusy
                                readonly property bool pressed: btnMouse.pressed && !devRow.isBusy

                                Layout.alignment: Qt.AlignVCenter
                                implicitWidth: Math.max(72, connLbl.implicitWidth + 18)
                                implicitHeight: 28
                                radius: Theme.controlRadius
                                opacity: devRow.isBusy ? 0.7 : 1.0
                                activeFocusOnTab: !devRow.isBusy
                                Accessible.role: Accessible.Button
                                Accessible.name: (devRow.isConnected ? "Disconnect " : "Connect ") + (devRow.dev ? (devRow.dev.name || devRow.devAddr) : "")
                                color: {
                                    if (devRow.isConnected) {
                                        if (pressed) return Theme.error;
                                        if (hovered) return Theme.alpha(Theme.error, 0.16);
                                        return Theme.alpha(Theme.fg1, Theme.isDark ? 0.07 : 0.05);
                                    }
                                    if (pressed) return Theme.brandBgPressed;
                                    if (hovered) return Theme.brandBg;
                                    return Theme.alpha(Theme.fg1, Theme.isDark ? 0.08 : 0.06);
                                }
                                border.width: activeFocus ? Theme.strokeThick : 0
                                border.color: activeFocus ? Theme.strokeFocus : "transparent"

                                Behavior on opacity { NumberAnimation { duration: Theme.durationFaster } }
                                Behavior on color { ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingEasyEase } }

                                function triggerToggle() {
                                    if (!devRow.dev || devRow.isBusy) return;
                                    if (devRow.isConnected) BluetoothPower.disconnectDevice(devRow.dev);
                                    else BluetoothPower.connectDevice(devRow.dev);
                                }

                                Keys.onReturnPressed: triggerToggle()
                                Keys.onSpacePressed: triggerToggle()

                                Text {
                                    id: connLbl
                                    anchors.centerIn: parent
                                    visible: !devRow.isBusy
                                    text: devRow.isConnected ? "Disconnect" : "Connect"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(11)
                                    font.weight: Font.Medium
                                    color: {
                                        if (devRow.isConnected) {
                                            if (connBtn.pressed) return Theme.on_error;
                                            if (connBtn.hovered) return Theme.error;
                                            return Theme.fg2;
                                        }
                                        return (connBtn.hovered || connBtn.pressed) ? Theme.fgOnBrand : Theme.fg1;
                                    }
                                    Behavior on color { ColorAnimation { duration: Theme.durationFaster } }
                                }

                                BaseCircularProgress {
                                    anchors.centerIn: parent
                                    visible: devRow.isBusy
                                    indeterminate: true
                                    size: 16
                                    strokeWidth: 2
                                    accentColor: devRow.isConnected ? Theme.error : Theme.primary
                                    trackColor: Theme.alpha(Theme.fg3, 0.22)
                                }

                                MouseArea {
                                    id: btnMouse
                                    anchors.fill: parent
                                    enabled: !devRow.isBusy
                                    hoverEnabled: true
                                    cursorShape: devRow.isBusy ? Qt.BusyCursor : Qt.PointingHandCursor
                                    onClicked: connBtn.triggerToggle()
                                }
                            }

                            // Forget / Remove device button (2-click safety confirm)
                            BaseButton {
                                visible: devRow.armedForget
                                Layout.alignment: Qt.AlignVCenter
                                variant: "danger"
                                size: "xs"
                                implicitHeight: 28
                                label: "Forget"
                                enabled: !devRow.isBusy
                                accessibleName: "Confirm forget " + (devRow.dev ? (devRow.dev.name || devRow.devAddr) : "")
                                onClicked: {
                                    if (!devRow.dev || devRow.isBusy) return;
                                    root.confirmForgetAddr = "";
                                    forgetConfirmTimer.stop();
                                    BluetoothPower.forgetDevice(devRow.dev);
                                }
                            }

                            BaseIconButton {
                                visible: !devRow.armedForget
                                Layout.alignment: Qt.AlignVCenter
                                variant: "standard"
                                danger: true
                                buttonSize: 28
                                iconSize: Theme.sf(14)
                                icon: "trash-2"
                                enabled: !devRow.isBusy
                                accessibleName: "Forget " + (devRow.dev ? (devRow.dev.name || devRow.devAddr) : "")
                                onClicked: {
                                    if (!devRow.dev || devRow.isBusy) return;
                                    root.confirmForgetAddr = devRow.devAddr;
                                    forgetConfirmTimer.restart();
                                }
                            }
                        }

                        // Clean borderless audio profile switcher (curated to at most 3 options)
                        ColumnLayout {
                            visible: devRow.isConnected && devRow.btProfiles.length >= 2
                            Layout.fillWidth: true
                            spacing: 8

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 1
                                color: Theme.alpha(Theme.fg1, Theme.isDark ? 0.08 : 0.07)
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Repeater {
                                    model: devRow.btProfiles
                                    delegate: Rectangle {
                                        id: profSeg
                                        required property var modelData
                                        readonly property bool isAct: !!modelData.active
                                        Layout.fillWidth: true
                                        Layout.preferredWidth: 0
                                        implicitHeight: 28
                                        radius: Theme.controlRadius
                                        Accessible.role: Accessible.Button
                                        Accessible.name: "Switch audio profile to " + profSeg.modelData.label
                                        color: isAct
                                               ? Theme.brandBg
                                               : (pfSegM.containsMouse
                                                   ? Theme.alpha(Theme.fg1, Theme.isDark ? 0.10 : 0.07)
                                                   : Theme.alpha(Theme.fg1, Theme.isDark ? 0.05 : 0.04))

                                        Behavior on color { ColorAnimation { duration: Theme.durationFaster } }

                                        Text {
                                            anchors.fill: parent
                                            anchors.leftMargin: 6
                                            anchors.rightMargin: 6
                                            horizontalAlignment: Text.AlignHCenter
                                            verticalAlignment: Text.AlignVCenter
                                            elide: Text.ElideRight
                                            text: profSeg.modelData.label
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.sf(11)
                                            font.weight: profSeg.isAct ? Font.DemiBold : Font.Medium
                                            color: profSeg.isAct ? Theme.fgOnBrand : Theme.fg2
                                        }

                                        MouseArea {
                                            id: pfSegM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: BluetoothPower.setBluetoothCardProfile(devRow.devAddr, String(profSeg.modelData.name))
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // ---- NEARBY / UNPAIRED DEVICES ----
        BaseSectionLabel {
            visible: BluetoothPower.discovering || nearbyList.count > 0
            title: "Nearby Devices"
            detail: BluetoothPower.discovering ? "Scanning…" : (BluetoothPower.nearbyDevices.length + " found")
            detailColor: BluetoothPower.discovering ? Theme.primary : Theme.fg3
        }

        ListView {
            id: nearbyList
            visible: count > 0
            Layout.fillWidth: true
            Layout.preferredHeight: count > 0 ? (count * 50 + (count - 1) * 6) : 0
            spacing: 6
            clip: true
            interactive: false
            boundsBehavior: Flickable.StopAtBounds
            model: nearbyModel

            delegate: Rectangle {
                id: nearRow
                required property var modelData
                readonly property var dev: modelData
                readonly property bool isBusy: BluetoothPower.isDeviceBusy(dev)

                width: nearbyList.width
                height: 50
                radius: Theme.cardRadius
                color: Theme.cardBg
                border.width: 1
                border.color: Theme.stroke2

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 10

                    Rectangle {
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                        Layout.alignment: Qt.AlignVCenter
                        radius: Theme.controlRadius
                        color: Theme.alpha(Theme.fg1, Theme.isDark ? 0.06 : 0.05)

                        BaseIcon {
                            anchors.centerIn: parent
                            icon: BluetoothPower.deviceIcon(nearRow.dev)
                            size: Theme.sf(15)
                            color: Theme.fg2
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 2
                        Text {
                            Layout.fillWidth: true
                            text: nearRow.dev ? (nearRow.dev.name || nearRow.dev.address) : ""
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.weight: Font.Medium
                            color: Theme.fg1
                        }
                        Text {
                            Layout.fillWidth: true
                            text: nearRow.isBusy ? "Pairing…" : (nearRow.dev ? nearRow.dev.address : "")
                            elide: Text.ElideRight
                            font.family: nearRow.isBusy ? Theme.fontFamily : Theme.monoFontFamily
                            font.pixelSize: Theme.sf(10)
                            color: nearRow.isBusy ? Theme.primary : Theme.fg3
                        }
                    }

                    Rectangle {
                        Layout.alignment: Qt.AlignVCenter
                        implicitWidth: 56
                        implicitHeight: 28
                        radius: Theme.controlRadius
                        opacity: nearRow.isBusy ? 0.7 : 1.0
                        Accessible.role: Accessible.Button
                        Accessible.name: "Pair " + (nearRow.dev ? (nearRow.dev.name || nearRow.dev.address) : "")
                        color: (!nearRow.isBusy && pairM.containsMouse)
                            ? Theme.brandBg
                            : Theme.alpha(Theme.fg1, Theme.isDark ? 0.08 : 0.06)
                        Behavior on color { ColorAnimation { duration: Theme.durationFaster } }

                        Text {
                            anchors.centerIn: parent
                            visible: !nearRow.isBusy
                            text: "Pair"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(11)
                            font.weight: Font.Medium
                            color: (!nearRow.isBusy && pairM.containsMouse) ? Theme.fgOnBrand : Theme.fg1
                        }
                        BaseCircularProgress {
                            anchors.centerIn: parent
                            visible: nearRow.isBusy
                            indeterminate: true
                            size: 16
                            strokeWidth: 2
                            accentColor: Theme.primary
                            trackColor: Theme.alpha(Theme.fg3, 0.22)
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

        Item {
            Layout.fillWidth: true
            visible: BluetoothPower.pairedDevices.length === 0 && BluetoothPower.nearbyDevices.length === 0
            implicitHeight: 36

            Text {
                anchors.centerIn: parent
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: BluetoothPower.discovering
                      ? "Scanning for nearby Bluetooth devices…"
                      : "No devices yet. Press scan to discover nearby devices."
                wrapMode: Text.WordWrap
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.fg3
            }
        }
    }
}
