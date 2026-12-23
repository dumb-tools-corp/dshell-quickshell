import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Available Wi-Fi networks list with two-click forget confirmation
// (extracted from WifiPanel.qml).
ColumnLayout {
    id: section

    required property var panel
    readonly property var root: section.panel
    property string confirmForgetSsid: ""

    Layout.fillWidth: true
    spacing: 10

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

    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            text: "Available Networks"
            color: Theme.primary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
        }

        Text {
            visible: netModel.values.length > 0
            text: netModel.values.length === 1 ? "1 network" : (netModel.values.length + " networks")
            color: Theme.outline
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
        }
    }

    // Material 3 Expressive Segmented List of available Wi-Fi networks
    ListView {
        id: netList
        visible: netModel.values.length > 0
        Layout.fillWidth: true
        Layout.preferredHeight: count > 0 ? (count * 52 + (count - 1) * Theme.listGap) : 0
        clip: true
        spacing: Theme.listGap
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
            readonly property bool isFirst: index === 0
            readonly property bool isLast: index === netList.count - 1
            readonly property int topR: (rowMouse.pressed ? Theme.pressMorphRadius : ((isFirst || isPrompt || (net && net.connected)) ? Theme.listOuterRadius : Theme.listInnerRadius))
            readonly property int botR: (rowMouse.pressed ? Theme.pressMorphRadius : ((isLast || isPrompt || (net && net.connected)) ? Theme.listOuterRadius : Theme.listInnerRadius))

            width: netList.width
            height: 52
            topLeftRadius: topR
            topRightRadius: topR
            bottomLeftRadius: botR
            bottomRightRadius: botR
            color: (isPrompt || (net && net.connected))
                ? Theme.primaryContainer
                : Theme.surfaceContainer
            border.color: isPrompt ? Theme.primary : Theme.outline_variant
            border.width: isPrompt ? 1 : (Theme.expressive ? 0 : 1)
            clip: true
            Accessible.role: Accessible.ListItem
            Accessible.name: (row.net ? row.net.name : "Wi-Fi network") + (row.net && row.net.connected ? ", connected" : "")

            Behavior on topLeftRadius { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionFastOvershoot } }
            Behavior on topRightRadius { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionFastOvershoot } }
            Behavior on bottomLeftRadius { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionFastOvershoot } }
            Behavior on bottomRightRadius { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionFastOvershoot } }
            Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

            Rectangle {
                anchors.fill: parent
                topLeftRadius: parent.topLeftRadius
                topRightRadius: parent.topRightRadius
                bottomLeftRadius: parent.bottomLeftRadius
                bottomRightRadius: parent.bottomRightRadius
                color: Theme.stateLayer((row.net && row.net.connected) ? Theme.on_primary_container : Theme.foreground, rowMouse.containsMouse, rowMouse.pressed, false)
            }

            MouseArea {
                id: rowMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                z: 0
                onClicked: section.root.connectTo(row.net)
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 10
                z: 1

                M3Icon {
                    Layout.preferredWidth: 22
                    Layout.alignment: Qt.AlignVCenter
                    icon: WifiState.signalGlyph(row.net ? row.net.signalStrength : 0)
                    size: Theme.fontSizeLarge
                    color: (row.net && row.net.connected) ? Theme.primary : Theme.foreground
                    Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        Layout.fillWidth: true
                        text: row.net ? row.net.name : ""
                        elide: Text.ElideRight
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall + 1
                        font.bold: !!row.net && row.net.connected
                        color: (row.net && row.net.connected) ? Theme.primary : Theme.foreground
                    }

                    Text {
                        Layout.fillWidth: true
                        text: {
                            if (!row.net) return "";
                            if (row.armedForget) return "Click Forget again to remove";
                            if (row.net.stateChanging) return "Connecting…";
                            if (row.net.connected) return "Connected";
                            if (row.net.known) return "Saved";
                            return WifiState.securityLabel(row.net);
                        }
                        elide: Text.ElideRight
                        font.family: Theme.fontFamily
                        font.pixelSize: section.root.fontSizeMicro
                        color: row.armedForget ? Theme.error : Theme.on_surface_variant
                    }
                }

                M3Button {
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

                M3IconButton {
                    visible: !!row.net && row.net.known && !row.armedForget
                    icon: "delete"
                    variant: "standard"
                    danger: true
                    buttonSize: 28
                    iconSize: Theme.sf(14)
                    accessibleName: "Forget " + (row.net ? row.net.name : "")
                    onClicked: {
                        if (!row.net) return;
                        section.confirmForgetSsid = String(row.net.name || "");
                        forgetConfirmTimer.restart();
                    }
                }

                M3Icon {
                    visible: !!row.net && !WifiState.isOpen(row.net)
                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredWidth: 20
                    icon: "lock"
                    size: Theme.sf(13)
                    color: Theme.on_surface_variant
                    opacity: 0.7
                }
            }
        }
    }

    Text {
        Layout.fillWidth: true
        visible: netModel.values.length === 0
        horizontalAlignment: Text.AlignHCenter
        text: "No other networks found. Try the rescan button."
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.on_surface_variant
    }
}
