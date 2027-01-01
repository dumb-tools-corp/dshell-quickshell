import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

// Removable Media / USB & Drive Manager popup:
// Lists connected USB/removable partitions with free space, 1-click Mount, Open, and Safe Eject.
PopupBase {
    id: root

    popupName: "drives"
    readonly property int maxPopupWidth: Math.min(344, screen ? Math.max(280, screen.width - Theme.popupGapLeft - Theme.popupGapRight) : 344)
    readonly property int maxPopupHeight: Math.min(460, screen ? Math.max(220, screen.height - Theme.barHeight - 40) : 460)
    implicitWidth: maxPopupWidth
    implicitHeight: maxPopupHeight

    readonly property var drives: Drives.drives
    readonly property bool loading: Drives.loading

    mask: Region { item: surfaceCard }

    function refresh() {
        Drives.refresh();
    }

    function runAction(cmd, msg) {
        Quickshell.execDetached(cmd);
        if (msg) Notify.status(msg);
        Drives.scheduleRefresh(900);
    }

    onOpenChanged: if (open) refresh()
    Component.onCompleted: if (open) refresh()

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
                glyph: "usb"
                title: "Removable Drives"
                subtitle: root.drives.length > 0 ? (root.drives.length + " CONNECTED") : "NONE"

                BaseLoadingIndicator {
                    visible: root.loading
                    running: root.loading
                    indicatorSize: 20
                }

                BaseIconButton {
                    visible: !root.loading
                    variant: "outlined"
                    iconSize: Math.max(12, Theme.sf(14))
                    icon: "refresh-cw"
                    accessibleName: "Refresh drives"
                    onClicked: root.refresh()
                }
            }

            BaseDivider {}

            Repeater {
                model: root.drives
                delegate: BaseCard {
                    id: drvCard
                    required property var modelData
                    readonly property bool mounted: String(modelData.mountpoint || "").length > 0

                    variant: drvCard.mounted ? "elevated" : "filled"
                    padding: 10
                    spacing: Theme.spaceS

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Theme.spaceS

                        BaseIcon {
                            icon: "usb"
                            size: Theme.sf(15)
                            filled: drvCard.mounted
                            color: drvCard.mounted ? Theme.compoundBrandFg : Theme.fg3
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: Theme.spaceXXS

                            Text {
                                Layout.fillWidth: true
                                text: drvCard.modelData.label
                                elide: Text.ElideRight
                                color: Theme.fg1
                                font.family: Theme.monoFontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.bold: true
                            }

                            Text {
                                Layout.fillWidth: true
                                text: drvCard.modelData.devPath
                                    + " · " + drvCard.modelData.size
                                    + (drvCard.modelData.fstype ? (" · " + drvCard.modelData.fstype.toUpperCase()) : "")
                                    + (drvCard.modelData.avail ? (" · " + drvCard.modelData.avail + " free") : "")
                                elide: Text.ElideRight
                                color: Theme.fg3
                                font.family: Theme.monoFontFamily
                                font.pixelSize: Theme.sf(9)
                            }
                        }
                    }

                    // Base UI usage bar when mounted
                    BaseProgressBar {
                        visible: drvCard.mounted
                        Layout.fillWidth: true
                        value: Math.max(0, Math.min(1, drvCard.modelData.usePct / 100.0))
                        accentColor: drvCard.modelData.usePct > 88 ? Theme.warning : Theme.compoundBrandBg
                        trackHeight: 4
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Theme.spaceSNudge

                        BaseButton {
                            visible: !drvCard.mounted
                            fillWidth: true
                            variant: "primary"
                            size: "xs"
                            icon: "usb"
                            label: "Mount"
                            onClicked: root.runAction(["udisksctl", "mount", "-b", drvCard.modelData.devPath], "Mounting " + drvCard.modelData.label + "…")
                        }

                        BaseButton {
                            visible: drvCard.mounted
                            fillWidth: true
                            variant: "tonal"
                            size: "xs"
                            icon: "folder-open"
                            label: "Open"
                            onClicked: {
                                Quickshell.execDetached(["xdg-open", drvCard.modelData.mountpoint]);
                                root.dismiss();
                            }
                        }

                        BaseButton {
                            fillWidth: true
                            variant: "outlined"
                            size: "xs"
                            icon: "eject"
                            label: "Safely Eject"
                            onClicked: root.runAction([
                                "sh", "-c",
                                "udisksctl unmount -b \"$1\" >/dev/null 2>&1; udisksctl power-off -b \"$2\" >/dev/null 2>&1",
                                "_", drvCard.modelData.devPath, drvCard.modelData.parentDev
                            ], "Safely ejected " + drvCard.modelData.label)
                        }
                    }
                }
            }

            EmptyState {
                visible: root.drives.length === 0
                glyph: "usb"
                title: root.loading ? "Scanning removable drives…" : "No removable drives connected"
            }
        }
    }
}
