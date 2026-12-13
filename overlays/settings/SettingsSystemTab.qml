import QtQuick
import QtQuick.Layouts
import "../.."
import "../../popups"
import "../../popups/panels"

// Standalone System Settings tab: embeds all 6 hardware & system panels directly inside
// SettingsCenter with a dedicated left category rail (never redirects to bar popups).
RowLayout {
    id: sysTab

    property bool active: false
    property string section: "display" // "display" | "audio" | "wifi" | "bluetooth" | "battery" | "status"
    signal requestDismiss()

    spacing: 0

    readonly property var sections: [
        { id: "display",   icon: "desktop_windows", label: "Displays",       sub: Display.primarySummary || "Monitors & scale" },
        { id: "audio",     icon: "volume_up",       label: "Audio & Mixer",  sub: Audio.nodeLabel(Audio.sink, "Output & apps") },
        { id: "wifi",      icon: "wifi",            label: "Network",        sub: WifiState.ssid || (WifiState.wiredConnected ? "Ethernet" : "Wi-Fi & VPN") },
        { id: "bluetooth", icon: "bluetooth",       label: "Bluetooth",      sub: BluetoothPower.subtitle || "Paired devices" },
        { id: "battery",   icon: "battery_full",    label: "Battery",        sub: Battery.percentage + "% · " + Battery.powerProfileLabel },
        { id: "status",    icon: "memory",          label: "System Status",  sub: ShellHealth.memorySummary }
    ]

    // Left Navigation Rail
    Rectangle {
        Layout.preferredWidth: 214
        Layout.fillHeight: true
        color: Theme.isExpressive ? Theme.surfaceContainer : Theme.surface

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 12
            spacing: 4

            Repeater {
                model: sysTab.sections
                delegate: Rectangle {
                    id: navItem
                    required property var modelData
                    readonly property bool sel: sysTab.section === modelData.id

                    Layout.fillWidth: true
                    implicitHeight: 48
                    radius: Theme.isExpressive ? 12 : Theme.controlRadius
                    color: sel ? (Theme.isExpressive ? Theme.primaryContainer : Theme.alpha(Theme.primary, 0.16))
                               : (niM.containsMouse ? Theme.surfaceContainerHigh : "transparent")
                    border.width: (!Theme.isExpressive && sel) ? 1 : 0
                    border.color: Theme.primary
                    Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10; anchors.rightMargin: 10
                        spacing: 10

                        M3Icon {
                            icon: navItem.modelData.icon
                            size: Theme.sf(17)
                            color: navItem.sel
                                ? (Theme.isExpressive ? Theme.onPrimaryContainer : Theme.primary)
                                : Theme.on_surface_variant
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                Layout.fillWidth: true
                                text: navItem.modelData.label
                                elide: Text.ElideRight
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.bold: navItem.sel
                                color: navItem.sel && Theme.isExpressive ? Theme.onPrimaryContainer : Theme.foreground
                            }
                            Text {
                                Layout.fillWidth: true
                                text: navItem.modelData.sub
                                elide: Text.ElideRight
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(9)
                                color: navItem.sel && Theme.isExpressive ? Theme.alpha(Theme.onPrimaryContainer, 0.78) : Theme.on_surface_variant
                            }
                        }
                    }

                    MouseArea {
                        id: niM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            sysTab.section = navItem.modelData.id;
                            panelScroll.contentY = 0;
                        }
                    }
                }
            }

            Item { Layout.fillHeight: true }
        }
    }

    // Hairline vertical separator
    Rectangle {
        Layout.preferredWidth: 1
        Layout.fillHeight: true
        color: Theme.alpha(Theme.outline_variant, 0.7)
    }

    // Right Scrollable Embedded Hardware Panel Host (zero popup redirection!)
    Flickable {
        id: panelScroll
        Layout.fillWidth: true
        Layout.fillHeight: true
        contentWidth: width
        contentHeight: panelHost.implicitHeight + 36
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Item {
            id: panelHost
            x: 20; y: 16
            width: panelScroll.width - 40
            implicitHeight: {
                if (sysTab.section === "display" && dispL.item) return dispL.item.implicitHeight;
                if (sysTab.section === "audio" && audioL.item) return audioL.item.implicitHeight;
                if (sysTab.section === "wifi" && wifiL.item) return wifiL.item.implicitHeight;
                if (sysTab.section === "bluetooth" && btL.item) return btL.item.implicitHeight;
                if (sysTab.section === "battery" && batL.item) return batL.item.implicitHeight;
                if (sysTab.section === "status" && statusL.item) return statusL.item.implicitHeight;
                return 240;
            }
            height: implicitHeight

            Loader {
                id: dispL; width: panelHost.width
                active: sysTab.active && sysTab.section === "display"; visible: active
                sourceComponent: DisplayPanel { width: dispL.width; showBack: false; active: dispL.active }
            }
            Loader {
                id: audioL; width: panelHost.width
                active: sysTab.active && sysTab.section === "audio"; visible: active
                sourceComponent: AudioPanel { width: audioL.width; showBack: false; active: audioL.active; onRequestDismiss: sysTab.requestDismiss() }
            }
            Loader {
                id: wifiL; width: panelHost.width
                active: sysTab.active && sysTab.section === "wifi"; visible: active
                sourceComponent: WifiPanel { width: wifiL.width; showBack: false; active: wifiL.active }
            }
            Loader {
                id: btL; width: panelHost.width
                active: sysTab.active && sysTab.section === "bluetooth"; visible: active
                sourceComponent: BluetoothPanel { width: btL.width; showBack: false; active: btL.active }
            }
            Loader {
                id: batL; width: panelHost.width
                active: sysTab.active && sysTab.section === "battery"; visible: active
                sourceComponent: BatteryPanel { width: batL.width; showBack: false; active: batL.active }
            }
            Loader {
                id: statusL; width: panelHost.width
                active: sysTab.active && sysTab.section === "status"; visible: active
                sourceComponent: SystemStatusPanel { width: statusL.width; showBack: false; active: statusL.active; onRequestDismiss: sysTab.requestDismiss() }
            }
        }
    }
}
