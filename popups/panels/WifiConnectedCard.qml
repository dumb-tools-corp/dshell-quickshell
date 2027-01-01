import QtQuick
import QtQuick.Layouts
import "../.."

// Base UI Active Connected Wi-Fi Hero Card:
// Bordered elevated card with accent outline, live signal bar, click-to-copy IP chip,
// Disconnect action, and crisp quick-tools bar.
BaseCard {
    id: card

    required property var panel
    readonly property var root: card.panel
    property bool ipCopied: false
    readonly property int signalPct: Math.max(0, Math.min(100, Math.round(WifiState.signalStrength * 100)))

    Timer {
        id: ipCopyResetTimer
        interval: 1600
        repeat: false
        onTriggered: card.ipCopied = false
    }

    visible: WifiState.connectedNetwork !== null
    variant: "elevated"
    radius: Theme.cardRadius
    padding: 14
    spacing: 12
    border.width: Theme.strokeThin
    border.color: Theme.alpha(Theme.compoundBrandStroke, Theme.isDark ? 0.42 : 0.34)

    // Top row: signal tile + SSID & live status chips + Disconnect button
    RowLayout {
        Layout.fillWidth: true
        spacing: 12

        Rectangle {
            Layout.preferredWidth: 40
            Layout.preferredHeight: 40
            Layout.alignment: Qt.AlignVCenter
            radius: Theme.controlRadius
            color: Theme.alpha(Theme.primary, Theme.isDark ? 0.14 : 0.10)
            border.width: Theme.strokeThin
            border.color: Theme.alpha(Theme.primary, 0.32)

            BaseIcon {
                anchors.centerIn: parent
                icon: WifiState.signalGlyph(WifiState.signalStrength)
                size: Theme.sf(18)
                color: Theme.primary
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 5

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: WifiState.ssid
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                    font.weight: Font.DemiBold
                    color: Theme.fg1
                }

                // Connected pill badge
                Rectangle {
                    Layout.alignment: Qt.AlignVCenter
                    implicitWidth: connBadgeRow.implicitWidth + 10
                    implicitHeight: 19
                    radius: Theme.radiusSm
                    color: Theme.alpha(Theme.success, 0.14)
                    border.width: 1
                    border.color: Theme.alpha(Theme.success, 0.32)

                    Row {
                        id: connBadgeRow
                        anchors.centerIn: parent
                        spacing: 5

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 5
                            height: 5
                            radius: Theme.radiusCircular
                            color: Theme.success
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Connected"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(9.5)
                            font.weight: Font.DemiBold
                            color: Theme.success
                        }
                    }
                }
            }

            // Secondary telemetry row: animated signal meter + percentage + click-to-copy IP chip
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                // Animated signal strength bar
                Rectangle {
                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredWidth: 44
                    Layout.preferredHeight: 4
                    radius: Theme.radiusCircular
                    color: Theme.bg4
                    clip: true

                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: Math.max(4, Math.round(parent.width * (card.signalPct / 100.0)))
                        radius: Theme.radiusCircular
                        color: card.signalPct >= 55 ? Theme.primary : (card.signalPct >= 28 ? Theme.warning : Theme.error)

                        Behavior on width {
                            enabled: !Config.reducedMotion
                            NumberAnimation { duration: Theme.durationNormal; easing.type: Theme.easingDecelerate }
                        }
                    }
                }

                Text {
                    Layout.alignment: Qt.AlignVCenter
                    text: card.signalPct + "%"
                    font.family: Theme.monoFontFamily
                    font.pixelSize: card.root.fontSizeMicro
                    font.weight: Font.Medium
                    color: Theme.fg2
                }

                // Click-to-copy IP address chip
                Rectangle {
                    visible: WifiState.wifiIp.length > 0
                    Layout.alignment: Qt.AlignVCenter
                    implicitWidth: ipRow.implicitWidth + 10
                    implicitHeight: 19
                    radius: Theme.radiusSm
                    color: card.ipCopied
                        ? Theme.alpha(Theme.success, 0.14)
                        : (ipMouse.containsMouse ? Theme.bg1Hover : Theme.bg1)
                    border.width: 1
                    border.color: card.ipCopied
                        ? Theme.alpha(Theme.success, 0.40)
                        : (ipMouse.containsMouse ? Theme.stroke1 : Theme.stroke2)

                    Behavior on color { ColorAnimation { duration: Theme.durationFaster } }
                    Behavior on border.color { ColorAnimation { duration: Theme.durationFaster } }

                    Row {
                        id: ipRow
                        anchors.centerIn: parent
                        spacing: 4

                        BaseIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            icon: card.ipCopied ? "check" : "copy"
                            size: Theme.sf(9.5)
                            color: card.ipCopied ? Theme.success : Theme.fg3
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: card.ipCopied ? "Copied" : WifiState.wifiIp
                            font.family: card.ipCopied ? Theme.fontFamily : Theme.monoFontFamily
                            font.pixelSize: card.root.fontSizeMicro
                            color: card.ipCopied ? Theme.success : (ipMouse.containsMouse ? Theme.fg1 : Theme.fg2)
                        }
                    }

                    MouseArea {
                        id: ipMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (WifiState.wifiIp && WifiState.copySecret(WifiState.wifiIp)) {
                                card.ipCopied = true;
                                ipCopyResetTimer.restart();
                            }
                        }
                    }
                }

                Item { Layout.fillWidth: true }
            }
        }

        // Crisp outlined Disconnect button that shifts to danger tint on hover
        Rectangle {
            id: disconnectBtn
            readonly property bool hovered: discMouse.containsMouse && enabled
            readonly property bool pressed: discMouse.pressed && enabled

            Layout.alignment: Qt.AlignVCenter
            implicitWidth: discRow.implicitWidth + 18
            implicitHeight: 30
            radius: Theme.controlRadius
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: "Disconnect Wi-Fi"
            color: pressed
                ? Theme.error
                : (hovered
                    ? Theme.alpha(Theme.error, 0.14)
                    : Theme.bg1)
            border.width: activeFocus ? Theme.strokeThick : Theme.strokeThin
            border.color: activeFocus
                ? Theme.strokeFocus
                : (hovered || pressed ? Theme.alpha(Theme.error, 0.55) : Theme.stroke2)

            Behavior on color { ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingEasyEase } }
            Behavior on border.color { ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingEasyEase } }

            function triggerDisconnect() {
                if (WifiState.connectedNetwork) {
                    const name = WifiState.connectedNetwork.name;
                    WifiState.connectedNetwork.disconnect();
                    card.root.setStatus("Disconnected from " + name, false);
                }
            }

            Keys.onReturnPressed: triggerDisconnect()
            Keys.onSpacePressed: triggerDisconnect()

            Row {
                id: discRow
                anchors.centerIn: parent
                spacing: 5

                BaseIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: "unlink"
                    size: Theme.sf(11)
                    color: disconnectBtn.pressed
                        ? Theme.on_error
                        : (disconnectBtn.hovered ? Theme.error : Theme.fg3)
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Disconnect"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(11)
                    font.weight: Font.Medium
                    color: disconnectBtn.pressed
                        ? Theme.on_error
                        : (disconnectBtn.hovered ? Theme.error : Theme.fg2)

                    Behavior on color { ColorAnimation { duration: Theme.durationFaster } }
                }
            }

            MouseArea {
                id: discMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: disconnectBtn.triggerDisconnect()
            }
        }
    }

    // Subtle hairline divider between network identity and quick tools
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 1
        color: Theme.stroke3
    }

    // Equal-width crisp quick-tools strip
    RowLayout {
        id: actionRow
        Layout.fillWidth: true
        spacing: 8

        readonly property bool showPortal: WifiState.captivePortal
        readonly property bool showExtend: !WifiState.captivePortal
            && ((!WifiState.hotspotActive && WifiState.isConnected && WifiState.hotspotSupportsConcurrent)
                || WifiState.extendingWifi)
        readonly property bool showHotspot: !WifiState.captivePortal && !WifiState.hotspotActive

        readonly property var toolItems: {
            const list = [
                {
                    id: "qr",
                    icon: "qr-code",
                    label: "Share QR",
                    active: card.root.qrOpen && card.root.qrTargetConn === "",
                    emphasized: false,
                    enabled: true,
                    accessibleName: "Show Wi-Fi QR code"
                },
                {
                    id: "hidden",
                    icon: "plus",
                    label: "Hidden",
                    active: card.root.hiddenOpen,
                    emphasized: false,
                    enabled: true,
                    accessibleName: "Join hidden Wi-Fi network"
                }
            ];
            if (showPortal) {
                list.push({
                    id: "portal",
                    icon: "globe",
                    label: "Sign in",
                    active: false,
                    emphasized: true,
                    enabled: true,
                    accessibleName: "Open Captive Portal"
                });
            }
            if (showExtend) {
                list.push({
                    id: "extend",
                    icon: "radio",
                    label: WifiState.hotspotBusy ? "Working…" : (WifiState.extendingWifi ? "Extending" : "Extend"),
                    active: WifiState.extendingWifi,
                    emphasized: false,
                    enabled: !WifiState.hotspotBusy,
                    accessibleName: WifiState.extendingWifi ? "Stop extending Wi-Fi" : "Extend current Wi-Fi range"
                });
            }
            if (showHotspot) {
                list.push({
                    id: "hotspot",
                    icon: "router",
                    label: "Hotspot",
                    active: card.root.hotspotOpen,
                    emphasized: false,
                    enabled: true,
                    accessibleName: "Create Wi-Fi hotspot"
                });
            }
            return list;
        }

        function triggerTool(id) {
            if (id === "qr") card.root.toggleQr("");
            else if (id === "hidden") card.root.toggleHiddenForm();
            else if (id === "portal") WifiState.openCaptivePortal();
            else if (id === "extend") {
                if (WifiState.extendingWifi) WifiState.stopHotspot();
                else card.root.startExtendWifi();
            } else if (id === "hotspot") card.root.toggleHotspotForm();
        }

        Repeater {
            model: actionRow.toolItems

            delegate: Rectangle {
                id: btn
                required property var modelData
                readonly property bool isActive: !!modelData.active
                readonly property bool isEmphasized: !!modelData.emphasized
                readonly property bool isFilled: isActive || isEmphasized
                readonly property bool hovered: btnMouse.containsMouse && enabled
                readonly property bool pressed: btnMouse.pressed && enabled

                Layout.fillWidth: true
                Layout.preferredWidth: 0
                Layout.minimumWidth: 0
                implicitHeight: 32
                radius: Theme.controlRadius
                enabled: modelData.enabled !== false
                opacity: enabled ? 1.0 : 0.48
                activeFocusOnTab: enabled
                Accessible.role: Accessible.Button
                Accessible.name: modelData.accessibleName || modelData.label
                color: {
                    if (isFilled) return pressed ? Theme.brandBgPressed : (hovered ? Theme.brandBgHover : Theme.brandBg);
                    if (pressed) return Theme.bg1Pressed;
                    if (hovered) return Theme.bg1Hover;
                    return Theme.bg1;
                }
                border.width: activeFocus ? Theme.strokeThick : Theme.strokeThin
                border.color: activeFocus
                    ? Theme.strokeFocus
                    : (isFilled ? Theme.compoundBrandStroke : (hovered ? Theme.stroke1 : Theme.stroke2))

                Behavior on color { ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingEasyEase } }
                Behavior on border.color { ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingEasyEase } }

                Keys.onReturnPressed: if (enabled) actionRow.triggerTool(btn.modelData.id)
                Keys.onSpacePressed: if (enabled) actionRow.triggerTool(btn.modelData.id)

                Row {
                    anchors.centerIn: parent
                    spacing: 5

                    BaseIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        icon: btn.modelData.icon
                        size: Theme.sf(12)
                        filled: btn.isFilled
                        color: btn.isFilled ? Theme.fgOnBrand : (btn.hovered ? Theme.primary : Theme.fg3)
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, Math.max(0, btn.width - Theme.sf(12) - 18))
                        text: btn.modelData.label
                        elide: Text.ElideRight
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(11)
                        font.weight: btn.isFilled ? Font.DemiBold : Font.Medium
                        color: btn.isFilled ? Theme.fgOnBrand : (btn.hovered ? Theme.fg1 : Theme.fg2)
                    }
                }

                MouseArea {
                    id: btnMouse
                    anchors.fill: parent
                    enabled: btn.enabled
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: actionRow.triggerTool(btn.modelData.id)
                }
            }
        }
    }
}
