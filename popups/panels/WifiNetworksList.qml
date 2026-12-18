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
        values: WifiState.networks
    }

    SectionLabel {
        title: "AVAILABLE NETWORKS"
        detail: WifiState.networks.length + " found"
    }

    // Non-interactive full-height ListView so the outer popup Flickable scrolls smoothly
    // with zero nested scroll contention.
    ListView {
        id: netList
        visible: WifiState.networks.length > 0
        Layout.fillWidth: true
        Layout.preferredHeight: count > 0 ? (count * 50 + (count - 1) * 4) : 0
        clip: true
        spacing: 4
        model: netModel
        boundsBehavior: Flickable.StopAtBounds
        interactive: false

        delegate: Rectangle {
            id: row
            required property var modelData
            readonly property var net: modelData
            readonly property bool isPrompt: section.root.promptNet === net
            readonly property bool armedForget: !!net && section.confirmForgetSsid === net.name

            width: netList.width
            height: 50
            radius: Config.cornerRadius
            color: rowMouse.containsMouse ? Theme.surface_variant
                 : (isPrompt ? Theme.alpha(Theme.primary, 0.12)
                 : (net && net.connected ? Theme.alpha(Theme.primary, 0.08) : "transparent"))
            border.color: isPrompt ? Theme.primary : "transparent"
            border.width: 1
            Accessible.role: Accessible.ListItem
            Accessible.name: (row.net ? row.net.name : "Wi-Fi network") + (row.net && row.net.connected ? ", connected" : "")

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

                Text {
                    Layout.preferredWidth: 20
                    horizontalAlignment: Text.AlignHCenter
                    readonly property string glyphName: WifiState.signalGlyph(row.net ? row.net.signalStrength : 0)
                    text: Theme.icon(glyphName)
                    font.family: Theme.iconFontFor(glyphName)
                    font.pixelSize: Theme.iconPx(glyphName, Theme.fontSizeLarge + 1)
                    color: (row.net && row.net.connected) ? Theme.primary : Theme.foreground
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

                Rectangle {
                    visible: !!row.net && row.net.known
                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredWidth: row.armedForget ? 50 : 22
                    Layout.preferredHeight: 22
                    radius: Theme.controlRadius
                    color: row.armedForget ? Theme.error
                         : (fgtM.containsMouse ? Theme.alpha(Theme.error, 0.14) : "transparent")
                    border.width: (row.armedForget || fgtM.containsMouse) ? 1 : 0
                    border.color: Theme.error
                    Accessible.role: Accessible.Button
                    Accessible.name: row.armedForget ? ("Confirm forget " + (row.net ? row.net.name : "")) : ("Forget " + (row.net ? row.net.name : ""))

                    Text {
                        visible: !row.armedForget
                        anchors.centerIn: parent
                        text: Theme.icon("󰅖")
                        font.family: Theme.iconFontFor("󰅖")
                        font.pixelSize: Theme.iconPx("󰅖", Theme.sf(12))
                        color: fgtM.containsMouse ? Theme.error : Theme.on_surface_variant
                        opacity: fgtM.containsMouse ? 1.0 : 0.55
                    }

                    Text {
                        visible: row.armedForget
                        anchors.centerIn: parent
                        text: "Forget"
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.max(9, section.root.fontSizeMicro - 1)
                        font.bold: true
                        color: Theme.on_error
                    }

                    MouseArea {
                        id: fgtM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!row.net) return;
                            const nm = String(row.net.name || "");
                            if (row.armedForget) {
                                section.confirmForgetSsid = "";
                                forgetConfirmTimer.stop();
                                WifiState.forgetNetwork(nm);
                                section.root.setStatus("Forgot saved network " + nm, false);
                            } else {
                                section.confirmForgetSsid = nm;
                                forgetConfirmTimer.restart();
                            }
                        }
                    }
                }

                Item {
                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredWidth: 22
                    Layout.preferredHeight: 22

                    Text {
                        visible: !!row.net && !WifiState.isOpen(row.net)
                        anchors.centerIn: parent
                        text: Theme.icon("󰒃")
                        font.family: Theme.iconFontFor("󰒃")
                        font.pixelSize: Theme.iconPx("󰒃", Theme.sf(12))
                        color: Theme.on_surface_variant
                        opacity: 0.6
                    }
                }
            }
        }
    }

    Text {
        Layout.fillWidth: true
        visible: WifiState.networks.length === 0
        horizontalAlignment: Text.AlignHCenter
        text: "No networks found. Try the rescan button."
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.on_surface_variant
    }
}
