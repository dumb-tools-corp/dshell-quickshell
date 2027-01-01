import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Available Wi-Fi networks list wrapped in a cohesive bordered card with
// live signal bars, Saved pills, two-click forget confirmation, and a crisp empty state.
ColumnLayout {
    id: section

    required property var panel
    readonly property var root: section.panel
    property string confirmForgetSsid: ""

    Layout.fillWidth: true
    spacing: 8

    Timer {
        id: forgetConfirmTimer
        interval: 3200
        repeat: false
        onTriggered: section.confirmForgetSsid = ""
    }

    ScriptModel {
        id: netModel
        values: {
            const all = Array.isArray(WifiState.networks) ? WifiState.networks : [];
            const activeSsid = String(WifiState.ssid || "");
            // Exclude the active network (by live flag OR SSID identity) since WifiConnectedCard already shows it above.
            return all.filter(n => {
                if (!n) return false;
                if (n.connected) return false;
                if (activeSsid.length > 0 && String(n.name || "") === activeSsid) return false;
                return true;
            });
        }
    }

    BaseSectionLabel {
        text: "AVAILABLE NETWORKS"
        detail: netModel.values.length > 0
            ? (netModel.values.length === 1 ? "1 NETWORK" : (netModel.values.length + " NETWORKS"))
            : (WifiState.rescanning ? "SCANNING…" : "0 NEARBY")
        detailColor: WifiState.rescanning ? Theme.primary : Theme.fg3
    }

    // Cohesive bordered card containing available Wi-Fi networks
    BaseCard {
        visible: netModel.values.length > 0
        variant: "elevated"
        padding: 0
        spacing: 0

        ListView {
            id: netList
            Layout.fillWidth: true
            Layout.preferredHeight: count > 0 ? (count * 54) : 0
            clip: true
            spacing: 0
            model: netModel
            boundsBehavior: Flickable.StopAtBounds
            interactive: false

            delegate: Rectangle {
                id: row
                required property var modelData
                required property int index
                readonly property var net: modelData
                readonly property bool isPrompt: section.root.promptNet === net
                readonly property bool armedForget: !!net && section.confirmForgetSsid === net.name
                readonly property int pct: Math.max(0, Math.min(100, Math.round((row.net ? row.net.signalStrength : 0) * 100)))

                width: netList.width
                height: 54
                color: isPrompt
                    ? Theme.alpha(Theme.primary, 0.12)
                    : (rowMouse.pressed
                        ? Theme.subtleBgPressed
                        : (rowMouse.containsMouse ? Theme.subtleBgHover : "transparent"))
                Accessible.role: Accessible.ListItem
                Accessible.name: (row.net ? row.net.name : "Wi-Fi network") + ", " + row.pct + "% signal"

                Behavior on color { ColorAnimation { duration: Theme.durationFaster } }

                MouseArea {
                    id: rowMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    z: 0
                    onClicked: section.root.connectTo(row.net)
                }

                // Bottom divider between rows
                Rectangle {
                    visible: row.index < netList.count - 1
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    anchors.bottom: parent.bottom
                    height: 1
                    color: Theme.stroke3
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 12
                    z: 1

                    Rectangle {
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                        Layout.alignment: Qt.AlignVCenter
                        radius: Theme.controlRadius
                        color: row.isPrompt ? Theme.alpha(Theme.primary, 0.16) : Theme.bg1
                        border.width: 1
                        border.color: row.isPrompt ? Theme.alpha(Theme.primary, 0.36) : Theme.stroke2

                        BaseIcon {
                            anchors.centerIn: parent
                            icon: WifiState.signalGlyph(row.net ? row.net.signalStrength : 0)
                            size: Theme.sf(15)
                            color: row.isPrompt ? Theme.primary : Theme.fg2
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 2

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Text {
                                Layout.fillWidth: true
                                text: row.net ? row.net.name : ""
                                elide: Text.ElideRight
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeBody1
                                font.weight: Font.Medium
                                color: row.isPrompt ? Theme.primary : Theme.fg1
                            }

                            Rectangle {
                                visible: !!row.net && row.net.known && !row.armedForget
                                Layout.alignment: Qt.AlignVCenter
                                implicitWidth: savedLbl.implicitWidth + 10
                                implicitHeight: 17
                                radius: Theme.radiusSm
                                color: Theme.alpha(Theme.primary, 0.12)
                                border.width: 1
                                border.color: Theme.alpha(Theme.primary, 0.28)

                                Text {
                                    id: savedLbl
                                    anchors.centerIn: parent
                                    text: "Saved"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(9)
                                    font.weight: Font.DemiBold
                                    color: Theme.primary
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Text {
                                Layout.fillWidth: true
                                text: {
                                    if (!row.net) return "";
                                    if (row.armedForget) return "Click Forget again to remove saved profile";
                                    if (row.net.stateChanging) return "Connecting…";
                                    return WifiState.securityLabel(row.net) + " · " + row.pct + "%";
                                }
                                elide: Text.ElideRight
                                font.family: Theme.fontFamily
                                font.pixelSize: section.root.fontSizeMicro
                                color: row.armedForget ? Theme.error : Theme.fg3
                            }
                        }
                    }

                    BaseButton {
                        visible: !!row.net && row.net.known && row.armedForget
                        variant: "danger"
                        size: "xs"
                        label: "Forget"
                        accessibleName: "Confirm forget " + (row.net ? row.net.name : "")
                        onClicked: {
                            if (!row.net) return;
                            const nm = String(row.net.name || "");
                            section.confirmForgetSsid = "";
                            forgetConfirmTimer.stop();
                            WifiState.forgetNetwork(nm);
                            section.root.setStatus("Forgot saved network " + nm, false);
                        }
                    }

                    BaseIconButton {
                        visible: !!row.net && row.net.known && !row.armedForget
                        icon: "trash-2"
                        variant: "standard"
                        danger: true
                        buttonSize: 28
                        iconSize: Theme.sf(13)
                        accessibleName: "Forget " + (row.net ? row.net.name : "")
                        onClicked: {
                            if (!row.net) return;
                            section.confirmForgetSsid = String(row.net.name || "");
                            forgetConfirmTimer.restart();
                        }
                    }

                    BaseIcon {
                        visible: !!row.net && !WifiState.isOpen(row.net)
                        Layout.alignment: Qt.AlignVCenter
                        icon: "lock"
                        size: Theme.sf(13)
                        color: Theme.fg3
                    }
                }
            }
        }
    }

    // Cohesive bordered empty state when no additional networks are found
    BaseCard {
        visible: netModel.values.length === 0
        variant: "elevated"
        padding: 14
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            Rectangle {
                Layout.preferredWidth: 34
                Layout.preferredHeight: 34
                Layout.alignment: Qt.AlignVCenter
                radius: Theme.controlRadius
                color: Theme.bg1
                border.width: Theme.strokeThin
                border.color: Theme.stroke2

                BaseIcon {
                    visible: !WifiState.rescanning
                    anchors.centerIn: parent
                    icon: "wifi"
                    size: Theme.sf(15)
                    color: Theme.fg3
                }

                BaseLoadingIndicator {
                    visible: WifiState.rescanning
                    running: WifiState.rescanning
                    anchors.centerIn: parent
                    indicatorSize: 16
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 2

                Text {
                    Layout.fillWidth: true
                    text: WifiState.rescanning
                        ? "Scanning for nearby networks…"
                        : (WifiState.connectedNetwork !== null ? "No other networks in range" : "No networks found")
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeBody1
                    font.weight: Font.Medium
                    color: Theme.fg2
                    elide: Text.ElideRight
                }

                Text {
                    Layout.fillWidth: true
                    text: WifiState.rescanning
                        ? "Looking for wireless access points"
                        : "Run a scan or join a hidden SSID manually"
                    font.family: Theme.fontFamily
                    font.pixelSize: section.root.fontSizeMicro
                    color: Theme.fg3
                    elide: Text.ElideRight
                }
            }

            BaseButton {
                visible: !WifiState.rescanning
                variant: "outlined"
                size: "xs"
                icon: "refresh-cw"
                label: "Rescan"
                accessibleName: "Rescan for nearby Wi-Fi networks"
                onClicked: WifiState.rescan()
            }
        }
    }
}
