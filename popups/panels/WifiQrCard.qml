import QtQuick
import QtQuick.Layouts
import "../.."
import "../../services"

// Inline Wi-Fi / Hotspot QR Code Share Card with symmetric collapse animation
// (extracted from WifiPanel.qml).
Item {
    id: qrSlot
    required property var panel
    readonly property real reveal: panel ? panel.qrReveal : 0.0

    visible: reveal > 0.002
    Layout.fillWidth: true
    Layout.topMargin: -10 * (1.0 - reveal)
    Layout.preferredHeight: qrCard.implicitHeight * reveal
    Layout.maximumHeight: qrCard.implicitHeight * reveal
    clip: true

    Rectangle {
        id: qrCard
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        implicitHeight: qrCol.implicitHeight + 20
        height: implicitHeight
        opacity: Math.min(1.0, Math.max(0.0, qrSlot.reveal))
        radius: Config.cornerRadius
        color: Theme.surface_variant
        border.width: 1
        border.color: Theme.alpha(Theme.primary, 0.55)

        ColumnLayout {
            id: qrCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 10
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    text: {
                        if (qrSlot.panel.qrLoading) return "Generating QR code…";
                        const isHs = WifiState.hotspotActive && qrSlot.panel.qrTargetConn.length > 0 && qrSlot.panel.qrTargetConn === WifiState.hotspotName;
                        return (isHs ? "Share Hotspot · " : "Share Wi-Fi · ") + (qrSlot.panel.qrSsid || (isHs ? WifiState.hotspotSsid : WifiState.ssid));
                    }
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true
                    color: Theme.foreground
                }
                Text {
                    text: Theme.icon("󰅖")
                    color: Theme.on_surface_variant; font.family: Theme.iconFontFor("󰅖"); font.pixelSize: Theme.fontSizeSmall + 1
                    Accessible.role: Accessible.Button
                    Accessible.name: "Close QR code"
                    MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: qrSlot.panel.qrOpen = false }
                }
            }

            // Constant-height 124px body prevents mid-animation height jumps while QR loads
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 124

                Text {
                    visible: qrSlot.panel.qrError.length > 0 && !qrSlot.panel.qrLoading
                    anchors.centerIn: parent
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: qrSlot.panel.qrError
                    color: Theme.error
                    font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                }

                RowLayout {
                    visible: qrSlot.panel.qrError.length === 0 || qrSlot.panel.qrLoading
                    anchors.fill: parent
                    spacing: 12

                    Rectangle {
                        Layout.preferredWidth: 124
                        Layout.preferredHeight: 124
                        radius: Config.cornerRadius
                        color: qrSlot.panel.qrSvgUri.length > 0 && !qrSlot.panel.qrLoading ? "#ffffff" : Theme.surface
                        border.width: 1
                        border.color: Theme.outline_variant
                        Behavior on color { ColorAnimation { duration: 140 } }

                        Text {
                            anchors.centerIn: parent
                            visible: qrSlot.panel.qrLoading || qrSlot.panel.qrSvgUri.length === 0
                            text: Theme.icon("󰐲")
                            color: Theme.outline
                            font.family: Theme.iconFontFor("󰐲")
                            font.pixelSize: Theme.sf(28)
                        }

                        Image {
                            anchors.fill: parent
                            anchors.margins: 4
                            asynchronous: true
                            cache: false
                            source: qrSlot.panel.qrSvgUri
                            sourceSize: Qt.size(160, 160)
                            smooth: false
                            fillMode: Image.PreserveAspectFit
                            opacity: (!qrSlot.panel.qrLoading && status === Image.Ready) ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 140 } }
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 6

                        Text {
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            text: qrSlot.panel.qrLoading
                                  ? "Preparing Wi-Fi credentials…"
                                  : "Scan with a phone camera to join automatically."
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily; font.pixelSize: qrSlot.panel.fontSizeMicro
                        }

                        RowLayout {
                            visible: !qrSlot.panel.qrLoading && qrSlot.panel.qrPassword.length > 0
                            Layout.fillWidth: true
                            spacing: 4

                            Text {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: qrSlot.panel.qrShowPass ? qrSlot.panel.qrPassword : "••••••••••••"
                                color: Theme.foreground
                                font.family: Theme.fontFamily; font.pixelSize: qrSlot.panel.fontSizeMicro; font.bold: true
                            }
                            Rectangle {
                                width: 24; height: 24; radius: Config.cornerRadius
                                color: qrPeekM.containsMouse ? Theme.surface : "transparent"
                                border.width: 1; border.color: Theme.outline_variant
                                Accessible.role: Accessible.Button
                                Accessible.name: qrSlot.panel.qrShowPass ? "Hide QR Wi-Fi password" : "Show QR Wi-Fi password"
                                Text { anchors.centerIn: parent; text: Theme.icon(qrSlot.panel.qrShowPass ? "󰈉" : "󰈈"); color: Theme.on_surface_variant; font.family: Theme.iconFontFor(qrSlot.panel.qrShowPass ? "󰈉" : "󰈈"); font.pixelSize: Theme.fontSizeSmall + 1 }
                                MouseArea { id: qrPeekM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: qrSlot.panel.qrShowPass = !qrSlot.panel.qrShowPass }
                            }
                            Rectangle {
                                width: 24; height: 24; radius: Config.cornerRadius
                                color: qrCopyM.containsMouse ? Theme.primary : Theme.surface
                                border.width: 1; border.color: qrCopyM.containsMouse ? Theme.primary : Theme.outline_variant
                                Accessible.role: Accessible.Button
                                Accessible.name: "Copy Wi-Fi password"
                                Text { anchors.centerIn: parent; text: Theme.icon("󰆏"); color: qrCopyM.containsMouse ? Theme.on_primary : Theme.foreground; font.family: Theme.iconFontFor("󰆏"); font.pixelSize: Theme.fontSizeSmall }
                                MouseArea {
                                    id: qrCopyM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: qrSlot.panel.copyWifiPassword(qrSlot.panel.qrPassword)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
