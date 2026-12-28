import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

// Live Privacy popup: every app currently accessing microphone, camera, or
// screen, with 1-click mute / stop actions and a shortcut into Settings.
PopupBase {
    id: root

    popupName: "privacy"
    readonly property int maxPopupWidth: Math.min(344, screen ? Math.max(280, screen.width - Theme.popupGapLeft - Theme.popupGapRight) : 344)
    readonly property int maxPopupHeight: Math.min(520, screen ? Math.max(220, screen.height - Theme.barHeight - 40) : 520)
    implicitWidth: maxPopupWidth
    implicitHeight: maxPopupHeight

    mask: Region { item: surfaceCard }

    onOpenChanged: if (open) PrivacyMonitor.refresh()
    Component.onCompleted: if (open) PrivacyMonitor.refresh()

    PopupSurface {
        id: surfaceCard
        animProgress: root.animProgress
        contentHeight: contentCol.implicitHeight
        contentPadding: 14
        maxSurfaceHeight: root.maxPopupHeight
        animateHeight: root.open && root._animShown
        clip: true

        ColumnLayout {
            id: contentCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 14
            spacing: 10

            PanelHeader {
                glyph: "visibility"
                glyphColor: Theme.warning
                title: "Privacy"
                subtitle: PrivacyMonitor.anyActive ? "HARDWARE IN USE" : "NO ACCESS"

                M3LoadingIndicator {
                    visible: PrivacyMonitor.loading
                    running: PrivacyMonitor.loading
                    indicatorSize: 20
                }

                IconButton {
                    visible: !PrivacyMonitor.loading
                    glyph: "refresh"
                    accessibleName: "Refresh privacy status"
                    onClicked: PrivacyMonitor.refresh()
                }
            }

            Divider {}

            Flickable {
                Layout.fillWidth: true
                implicitHeight: Math.min(300, listsCol.implicitHeight)
                contentWidth: width
                contentHeight: listsCol.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                ColumnLayout {
                    id: listsCol
                    width: parent.width
                    spacing: 12

                    // ---- Microphone ----
                    ColumnLayout {
                        visible: PrivacyMonitor.micActive
                        Layout.fillWidth: true
                        spacing: 6

                        SectionLabel {
                            title: "MICROPHONE"
                            detail: String(PrivacyMonitor.micApps.length)
                            detailColor: Theme.warning
                        }

                        Repeater {
                            model: PrivacyMonitor.micApps
                            delegate: M3Card {
                                required property var modelData
                                readonly property var entry: modelData || ({})
                                readonly property bool hasPid: Number(entry.pid || 0) > 0
                                Layout.fillWidth: true
                                variant: "filled"
                                padding: 10
                                spacing: 8

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    M3Icon {
                                        icon: "mic"
                                        size: Theme.sf(15)
                                        color: Theme.warning
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1
                                        Text {
                                            Layout.fillWidth: true
                                            text: String(entry.app || "Microphone")
                                            elide: Text.ElideRight
                                            color: Theme.foreground
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fontSizeSmall
                                            font.bold: true
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: [String(entry.binary || ""), String(entry.mediaName || ""), hasPid ? ("PID " + entry.pid) : ""].filter(function (s) { return s.length > 0; }).join(" · ")
                                            elide: Text.ElideRight
                                            color: Theme.on_surface_variant
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.sf(9)
                                        }
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    M3Button {
                                        fillWidth: true
                                        variant: "tonal"
                                        size: "xs"
                                        icon: "mic_off"
                                        label: "Mute Microphone"
                                        onClicked: PrivacyMonitor.muteDefaultMic()
                                    }
                                    M3Button {
                                        fillWidth: true
                                        variant: "outlined"
                                        size: "xs"
                                        icon: "close"
                                        label: "Stop Stream"
                                        enabled: hasPid
                                        onClicked: PrivacyMonitor.stopAppStream(entry.pid)
                                    }
                                }
                            }
                        }
                    }

                    // ---- Camera ----
                    ColumnLayout {
                        visible: PrivacyMonitor.cameraActive
                        Layout.fillWidth: true
                        spacing: 6

                        SectionLabel {
                            title: "CAMERA"
                            detail: String(PrivacyMonitor.cameraApps.length)
                            detailColor: Theme.success
                        }

                        Repeater {
                            model: PrivacyMonitor.cameraApps
                            delegate: M3Card {
                                required property var modelData
                                readonly property var entry: modelData || ({})
                                readonly property bool hasPid: Number(entry.pid || 0) > 0
                                Layout.fillWidth: true
                                variant: "filled"
                                padding: 10
                                spacing: 8

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    M3Icon {
                                        icon: "videocam"
                                        size: Theme.sf(15)
                                        color: Theme.success
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1
                                        Text {
                                            Layout.fillWidth: true
                                            text: String(entry.app || "Camera")
                                            elide: Text.ElideRight
                                            color: Theme.foreground
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fontSizeSmall
                                            font.bold: true
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: [String(entry.binary || ""), String(entry.mediaName || ""), hasPid ? ("PID " + entry.pid) : ""].filter(function (s) { return s.length > 0; }).join(" · ")
                                            elide: Text.ElideRight
                                            color: Theme.on_surface_variant
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.sf(9)
                                        }
                                    }
                                }

                                M3Button {
                                    Layout.fillWidth: true
                                    variant: "outlined"
                                    size: "xs"
                                    icon: "close"
                                    label: "Stop Stream"
                                    enabled: hasPid
                                    onClicked: PrivacyMonitor.stopAppStream(entry.pid)
                                }
                            }
                        }
                    }

                    // ---- Screen sharing ----
                    ColumnLayout {
                        visible: PrivacyMonitor.screenActive
                        Layout.fillWidth: true
                        spacing: 6

                        SectionLabel {
                            title: "SCREEN SHARING"
                            detail: String(PrivacyMonitor.screenApps.length)
                            detailColor: "#c586ff"
                        }

                        Repeater {
                            model: PrivacyMonitor.screenApps
                            delegate: M3Card {
                                required property var modelData
                                readonly property var entry: modelData || ({})
                                readonly property bool hasPid: Number(entry.pid || 0) > 0
                                Layout.fillWidth: true
                                variant: "filled"
                                padding: 10
                                spacing: 8

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    M3Icon {
                                        icon: "monitor"
                                        size: Theme.sf(15)
                                        color: "#c586ff"
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1
                                        Text {
                                            Layout.fillWidth: true
                                            text: String(entry.app || "Screen Share")
                                            elide: Text.ElideRight
                                            color: Theme.foreground
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fontSizeSmall
                                            font.bold: true
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: [String(entry.binary || ""), String(entry.mediaName || ""), hasPid ? ("PID " + entry.pid) : ""].filter(function (s) { return s.length > 0; }).join(" · ")
                                            elide: Text.ElideRight
                                            color: Theme.on_surface_variant
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.sf(9)
                                        }
                                    }
                                }

                                M3Button {
                                    Layout.fillWidth: true
                                    variant: "outlined"
                                    size: "xs"
                                    icon: "close"
                                    label: "Stop Stream"
                                    enabled: hasPid
                                    onClicked: PrivacyMonitor.stopAppStream(entry.pid)
                                }
                            }
                        }
                    }

                    EmptyState {
                        visible: !PrivacyMonitor.anyActive
                        glyph: "visibility_off"
                        title: PrivacyMonitor.loading ? "Checking hardware access…" : "No apps are using hardware"
                        subtitle: "Microphone, camera and screen sharing are idle"
                    }
                }
            }

            M3Button {
                Layout.fillWidth: true
                variant: "filled"
                size: "sm"
                icon: "settings"
                label: "Open Privacy & Security Settings"
                onClicked: {
                    Quickshell.execDetached(["quickshell", "ipc", "call", "settings", "open", "privacy"]);
                    root.dismiss();
                }
            }
        }
    }
}
