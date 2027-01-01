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

    property bool _pollingAcquired: false

    function _syncPolling() {
        if (root.open && !root._pollingAcquired) {
            root._pollingAcquired = true;
            PrivacyMonitor.acquirePolling();
        } else if (!root.open && root._pollingAcquired) {
            root._pollingAcquired = false;
            PrivacyMonitor.releasePolling();
        }
    }

    onOpenChanged: {
        _syncPolling();
        if (open) PrivacyMonitor.refresh();
    }
    Component.onCompleted: {
        _syncPolling();
        if (open) PrivacyMonitor.refresh();
    }
    Component.onDestruction: {
        if (root._pollingAcquired) {
            root._pollingAcquired = false;
            PrivacyMonitor.releasePolling();
        }
    }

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
            spacing: Theme.spaceMNudge

            PanelHeader {
                glyph: "eye"
                glyphColor: Theme.warning
                title: "Privacy"
                subtitle: PrivacyMonitor.anyActive ? "HARDWARE IN USE" : "NO ACCESS"

                BaseLoadingIndicator {
                    visible: PrivacyMonitor.loading
                    running: PrivacyMonitor.loading
                    indicatorSize: 20
                }

                BaseIconButton {
                    visible: !PrivacyMonitor.loading
                    variant: "outlined"
                    iconSize: Math.max(12, Theme.sf(14))
                    icon: "refresh-cw"
                    accessibleName: "Refresh privacy status"
                    onClicked: PrivacyMonitor.refresh()
                }
            }

            BaseDivider {}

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
                    spacing: Theme.spaceM

                    // ---- Microphone ----
                    ColumnLayout {
                        visible: PrivacyMonitor.micActive
                        Layout.fillWidth: true
                        spacing: Theme.spaceSNudge

                        BaseSectionLabel {
                            title: "MICROPHONE"
                            detail: String(PrivacyMonitor.micApps.length)
                            detailColor: Theme.warning
                        }

                        Repeater {
                            model: PrivacyMonitor.micApps
                            delegate: BaseCard {
                                required property var modelData
                                readonly property var entry: modelData || ({})
                                readonly property bool hasPid: Number(entry.pid || 0) > 0
                                Layout.fillWidth: true
                                variant: "filled"
                                padding: 10
                                spacing: Theme.spaceS

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: Theme.spaceS

                                    BaseIcon {
                                        icon: "mic"
                                        size: Theme.sf(15)
                                        color: Theme.warning
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: Theme.spaceXXS
                                        Text {
                                            Layout.fillWidth: true
                                            text: String(entry.app || "Microphone")
                                            elide: Text.ElideRight
                                            color: Theme.fg1
                                            font.family: Theme.monoFontFamily
                                            font.pixelSize: Theme.fontSizeSmall
                                            font.bold: true
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: [String(entry.binary || ""), String(entry.mediaName || ""), hasPid ? ("PID " + entry.pid) : ""].filter(function (s) { return s.length > 0; }).join(" · ")
                                            elide: Text.ElideRight
                                            color: Theme.fg3
                                            font.family: Theme.monoFontFamily
                                            font.pixelSize: Theme.sf(9)
                                        }
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: Theme.spaceSNudge
                                    BaseButton {
                                        fillWidth: true
                                        variant: "tonal"
                                        size: "xs"
                                        icon: "mic-off"
                                        label: "Mute Microphone"
                                        onClicked: PrivacyMonitor.muteDefaultMic()
                                    }
                                    BaseButton {
                                        fillWidth: true
                                        variant: "outlined"
                                        size: "xs"
                                        icon: "x"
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
                        spacing: Theme.spaceSNudge

                        BaseSectionLabel {
                            title: "CAMERA"
                            detail: String(PrivacyMonitor.cameraApps.length)
                            detailColor: Theme.success
                        }

                        Repeater {
                            model: PrivacyMonitor.cameraApps
                            delegate: BaseCard {
                                required property var modelData
                                readonly property var entry: modelData || ({})
                                readonly property bool hasPid: Number(entry.pid || 0) > 0
                                Layout.fillWidth: true
                                variant: "filled"
                                padding: 10
                                spacing: Theme.spaceS

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: Theme.spaceS

                                    BaseIcon {
                                        icon: "video"
                                        size: Theme.sf(15)
                                        color: Theme.success
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: Theme.spaceXXS
                                        Text {
                                            Layout.fillWidth: true
                                            text: String(entry.app || "Camera")
                                            elide: Text.ElideRight
                                            color: Theme.fg1
                                            font.family: Theme.monoFontFamily
                                            font.pixelSize: Theme.fontSizeSmall
                                            font.bold: true
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: [String(entry.binary || ""), String(entry.mediaName || ""), hasPid ? ("PID " + entry.pid) : ""].filter(function (s) { return s.length > 0; }).join(" · ")
                                            elide: Text.ElideRight
                                            color: Theme.fg3
                                            font.family: Theme.monoFontFamily
                                            font.pixelSize: Theme.sf(9)
                                        }
                                    }
                                }

                                BaseButton {
                                    Layout.fillWidth: true
                                    variant: "outlined"
                                    size: "xs"
                                    icon: "x"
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
                        spacing: Theme.spaceSNudge

                        BaseSectionLabel {
                            title: "SCREEN SHARING"
                            detail: String(PrivacyMonitor.screenApps.length)
                            detailColor: Theme.compoundBrandFg
                        }

                        Repeater {
                            model: PrivacyMonitor.screenApps
                            delegate: BaseCard {
                                required property var modelData
                                readonly property var entry: modelData || ({})
                                readonly property bool hasPid: Number(entry.pid || 0) > 0
                                Layout.fillWidth: true
                                variant: "filled"
                                padding: 10
                                spacing: Theme.spaceS

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: Theme.spaceS

                                    BaseIcon {
                                        icon: "monitor"
                                        size: Theme.sf(15)
                                        color: Theme.compoundBrandFg
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: Theme.spaceXXS
                                        Text {
                                            Layout.fillWidth: true
                                            text: String(entry.app || "Screen Share")
                                            elide: Text.ElideRight
                                            color: Theme.fg1
                                            font.family: Theme.monoFontFamily
                                            font.pixelSize: Theme.fontSizeSmall
                                            font.bold: true
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: [String(entry.binary || ""), String(entry.mediaName || ""), hasPid ? ("PID " + entry.pid) : ""].filter(function (s) { return s.length > 0; }).join(" · ")
                                            elide: Text.ElideRight
                                            color: Theme.fg3
                                            font.family: Theme.monoFontFamily
                                            font.pixelSize: Theme.sf(9)
                                        }
                                    }
                                }

                                BaseButton {
                                    Layout.fillWidth: true
                                    variant: "outlined"
                                    size: "xs"
                                    icon: "x"
                                    label: "Stop Stream"
                                    enabled: hasPid
                                    onClicked: PrivacyMonitor.stopAppStream(entry.pid)
                                }
                            }
                        }
                    }

                    EmptyState {
                        visible: !PrivacyMonitor.anyActive
                        glyph: "eye-off"
                        title: PrivacyMonitor.loading ? "Checking hardware access…" : "No apps are using hardware"
                        subtitle: "Microphone, camera and screen sharing are idle"
                    }
                }
            }

            BaseButton {
                Layout.fillWidth: true
                variant: "primary"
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
