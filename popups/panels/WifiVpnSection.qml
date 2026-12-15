import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// VPN / WireGuard / Tailscale tunnels & exit-node switcher section for WifiPanel.
ColumnLayout {
    id: root

    ScriptModel {
        id: exitNodesModel
        values: WifiState.tailscaleExitNodes
        objectProp: "id"
    }

    ScriptModel {
        id: vpnModel
        values: WifiState.vpnConnections
        objectProp: "name"
    }

    Layout.fillWidth: true
    visible: WifiState.vpnConnections.length > 0 || WifiState.tailscaleAvailable
    spacing: 6

    SectionLabel {
        title: "VPN & TUNNELS"
        detail: WifiState.anyVpnActive ? "Protected" : "Off"
    }

    // Tailscale row (shown only when tailscale CLI is present)
    Rectangle {
        visible: WifiState.tailscaleAvailable
        Layout.fillWidth: true
        implicitHeight: 40
        radius: Config.cornerRadius
        color: WifiState.tailscaleActive ? Theme.alpha(Theme.primary, 0.12)
             : (tsMouse.containsMouse ? Theme.surface_variant : "transparent")
        border.width: 1
        border.color: WifiState.tailscaleActive ? Theme.alpha(Theme.primary, 0.5) : Theme.outline_variant

        MouseArea {
            id: tsMouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.NoButton
            z: 0
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            spacing: 8
            z: 1

            Text {
                text: Theme.icon("󰦝")
                font.family: Theme.iconFontFor("󰦝"); font.pixelSize: Theme.fontSizeLarge
                color: WifiState.tailscaleActive ? Theme.primary : Theme.on_surface_variant
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Text {
                    Layout.fillWidth: true
                    text: "Tailscale"
                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: WifiState.tailscaleActive
                    color: WifiState.tailscaleActive ? Theme.primary : Theme.foreground
                }
                Text {
                    Layout.fillWidth: true
                    text: WifiState.vpnBusyName === "__tailscale__" ? "Updating…"
                        : (WifiState.tailscaleActive
                            ? ((WifiState.tailscaleIp || "Connected")
                               + (WifiState.tailscaleExitNode ? (" · Exit " + WifiState.tailscaleExitNode) : ""))
                            : "Disconnected")
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10)
                    color: Theme.on_surface_variant
                }
            }
            ToggleSwitch {
                checked: WifiState.tailscaleActive
                Accessible.role: Accessible.CheckBox
                Accessible.name: "Toggle Tailscale"
                onToggled: WifiState.toggleTailscale()
            }
        }
    }

    // Tailscale Exit Node switcher (shown when connected and exit nodes exist)
    Rectangle {
        visible: WifiState.tailscaleAvailable && WifiState.tailscaleActive && WifiState.tailscaleExitNodes.length > 0
        Layout.fillWidth: true
        implicitHeight: tsExitCol.implicitHeight + 16
        radius: Config.cornerRadius
        color: Theme.surface_variant
        border.width: 1
        border.color: WifiState.activeExitNodeId.length > 0
                      ? Theme.alpha(Theme.primary, 0.45)
                      : Theme.outline_variant

        ColumnLayout {
            id: tsExitCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 8
            spacing: 6

            SectionLabel {
                title: "TAILSCALE EXIT NODE"
                detail: WifiState.tailscaleExitNode.length > 0 ? WifiState.tailscaleExitNode : "None"
                detailColor: WifiState.tailscaleExitNode.length > 0 ? Theme.primary : Theme.outline
            }

            Flow {
                Layout.fillWidth: true
                spacing: 4

                Rectangle {
                    id: noneExitChip
                    readonly property bool isSelected: WifiState.activeExitNodeId.length === 0
                    width: noneExitLbl.implicitWidth + 14
                    height: 24
                    radius: Config.cornerRadius
                    color: isSelected ? Theme.primary : (noneExitM.containsMouse ? Theme.surface : "transparent")
                    border.width: 1
                    border.color: isSelected ? Theme.primary : Theme.outline_variant

                    Text {
                        id: noneExitLbl
                        anchors.centerIn: parent
                        text: "None"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        font.bold: noneExitChip.isSelected
                        color: noneExitChip.isSelected ? Theme.on_primary : Theme.foreground
                    }

                    MouseArea {
                        id: noneExitM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (!noneExitChip.isSelected) WifiState.setTailscaleExitNode("")
                    }
                }

                Repeater {
                    model: exitNodesModel
                    delegate: Rectangle {
                        id: exitChip
                        required property var modelData
                        readonly property bool isSelected: WifiState.activeExitNodeId === modelData.id
                        readonly property bool isOnline: modelData.online !== false
                        width: exitLbl.implicitWidth + 14
                        height: 24
                        radius: Config.cornerRadius
                        opacity: isOnline || isSelected ? 1.0 : 0.55
                        color: isSelected ? Theme.primary : (exM.containsMouse ? Theme.surface : "transparent")
                        border.width: 1
                        border.color: isSelected ? Theme.primary : Theme.outline_variant

                        Text {
                            id: exitLbl
                            anchors.centerIn: parent
                            text: exitChip.modelData.label + (exitChip.isOnline ? "" : " (off)")
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            font.bold: exitChip.isSelected
                            color: exitChip.isSelected ? Theme.on_primary : Theme.foreground
                        }

                        MouseArea {
                            id: exM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!exitChip.isSelected) {
                                    WifiState.setTailscaleExitNode(exitChip.modelData.id || exitChip.modelData.ip);
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    Repeater {
        model: vpnModel
        delegate: Rectangle {
            id: vpnRow
            required property var modelData
            readonly property bool isActive: !!modelData.active
            readonly property bool isBusy: WifiState.vpnBusyName === modelData.name

            Layout.fillWidth: true
            implicitHeight: 40
            radius: Config.cornerRadius
            color: isActive ? Theme.alpha(Theme.primary, 0.12)
                 : (vpnMouse.containsMouse ? Theme.surface_variant : "transparent")
            border.width: 1
            border.color: isActive ? Theme.alpha(Theme.primary, 0.5) : Theme.outline_variant

            MouseArea {
                id: vpnMouse
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.NoButton
                z: 0
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 8
                z: 1

                Text {
                    text: Theme.icon("󰖂")
                    font.family: Theme.iconFontFor("󰖂"); font.pixelSize: Theme.fontSizeLarge
                    color: vpnRow.isActive ? Theme.primary : Theme.on_surface_variant
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1
                    Text {
                        Layout.fillWidth: true
                        text: vpnRow.modelData.name
                        elide: Text.ElideRight
                        font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: vpnRow.isActive
                        color: vpnRow.isActive ? Theme.primary : Theme.foreground
                    }
                    Text {
                        Layout.fillWidth: true
                        text: vpnRow.isBusy ? (vpnRow.isActive ? "Disconnecting…" : "Connecting…")
                            : (vpnRow.modelData.type === "wireguard" ? "WireGuard" : "VPN")
                              + (vpnRow.isActive ? " · Connected" : "")
                        font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10)
                        color: Theme.on_surface_variant
                    }
                }
                ToggleSwitch {
                    checked: vpnRow.isActive
                    Accessible.role: Accessible.CheckBox
                    Accessible.name: "Toggle VPN " + vpnRow.modelData.name
                    onToggled: WifiState.toggleVpn(vpnRow.modelData.name, vpnRow.isActive)
                }
            }
        }
    }
}
