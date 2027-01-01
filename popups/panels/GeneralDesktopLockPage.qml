import QtQuick
import QtQuick.Layouts
import "../.."
import ".."

// Sub-pages of GeneralSettingsPanel: Bar Elements ("elements"), Desktop & Overlays ("desktop"),
// and Lock Screen ("lock"). Dock settings live in GeneralDockPage.
ColumnLayout {
    id: pgs

    required property var panel
    readonly property var root: pgs.panel

    visible: pgs.root.embeddedInSettings
        ? (pgs.root.activeTab === "bar")
        : (pgs.root.page === "elements" || pgs.root.page === "desktop" || pgs.root.page === "lock")
    Layout.fillWidth: true
    spacing: 12

    // =========================================================================
    // SUB-PAGE: BAR ELEMENTS & HIDDEN TRAY APPS
    // =========================================================================
    ColumnLayout {
        visible: pgs.root.embeddedInSettings
            ? (pgs.root.activeTab === "bar")
            : (pgs.root.page === "elements")
        Layout.fillWidth: true
        spacing: 12

        BarLayoutEditor {
            Layout.fillWidth: true
            showHeader: true
        }

        ColumnLayout {
            visible: pgs.root.advancedVisible && Array.isArray(Config.trayHiddenApps) && Config.trayHiddenApps.length > 0
            Layout.fillWidth: true
            spacing: 6

            BaseSectionLabel {
                title: "HIDDEN TRAY APPS"
                detail: String(Array.isArray(Config.trayHiddenApps) ? Config.trayHiddenApps.length : 0)
            }

            SectionCard {
                Repeater {
                    model: Array.isArray(Config.trayHiddenApps) ? Config.trayHiddenApps : []
                    delegate: ColumnLayout {
                        id: hidWrap
                        required property string modelData
                        required property int index
                        Layout.fillWidth: true
                        spacing: 8

                        BaseDivider { subtle: true; visible: index > 0 }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                Layout.fillWidth: true
                                text: hidWrap.modelData
                                elide: Text.ElideRight
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                color: Theme.foreground
                            }

                            Rectangle {
                                implicitWidth: 52
                                implicitHeight: 24
                                radius: Theme.radiusPill
                                Accessible.role: Accessible.Button
                                Accessible.name: "Show " + hidWrap.modelData + " in tray"
                                color: unhideM.containsMouse ? Theme.primary : Theme.surface
                                border.width: 1
                                border.color: unhideM.containsMouse ? Theme.primary : Theme.outline_variant

                                Text {
                                    anchors.centerIn: parent
                                    text: "Show"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(10)
                                    font.bold: true
                                    color: unhideM.containsMouse ? Theme.on_primary : Theme.foreground
                                }

                                MouseArea {
                                    id: unhideM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Config.unhideTrayApp(hidWrap.modelData)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // SUB-PAGE: DESKTOP & OVERLAYS
    // =========================================================================
    ColumnLayout {
        visible: !pgs.root.singlePage && pgs.root.page === "desktop"
        Layout.fillWidth: true
        spacing: 12

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6

            BaseSectionLabel { title: "DESKTOP" }

            SectionCard {
                SettingRow {
                    label: "Desktop widgets"
                    type: "bool"
                    value: Config.desktopWidgetsEnabled
                    onChangedTo: (v) => Config.set("desktopWidgetsEnabled", v)
                }

                BaseDivider { subtle: true }

                SettingRow {
                    label: "Snap widgets to grid"
                    type: "bool"
                    enabled: Config.desktopWidgetsEnabled
                    value: Config.desktopGridSnap
                    onChangedTo: (v) => Config.set("desktopGridSnap", v)
                }

                BaseDivider { subtle: true }

                SettingRow {
                    label: "Auto-color folder names"
                    hint: "Contrast folder text against wallpaper"
                    type: "bool"
                    value: Config.folderSmartContrast
                    onChangedTo: (v) => HyprSettings.setConfig("folderSmartContrast", v, "Folder auto text color")
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6

            BaseSectionLabel { title: "OVERLAYS" }

            SectionCard {
                SettingRow {
                    label: "Native OSD"
                    hint: "Volume, brightness & lock-key pills"
                    type: "bool"
                    value: Config.nativeOsdEnabled
                    onChangedTo: (v) => Config.set("nativeOsdEnabled", v)
                }

                BaseDivider { subtle: true }

                SettingRow {
                    label: "Suppress OSD in fullscreen"
                    type: "bool"
                    enabled: Config.nativeOsdEnabled
                    value: Config.osdSuppressFullscreen
                    onChangedTo: (v) => Config.set("osdSuppressFullscreen", v)
                }

                BaseDivider { subtle: true }

                SettingRow {
                    label: "Window snap overlays"
                    type: "bool"
                    value: Config.floatSnapEnabled
                    onChangedTo: (v) => Config.set("floatSnapEnabled", v)
                }
            }
        }
    }

    // =========================================================================
    // SUB-PAGE: LOCK SCREEN
    // =========================================================================
    ColumnLayout {
        visible: !pgs.root.singlePage && pgs.root.page === "lock"
        Layout.fillWidth: true
        spacing: 6

        BaseSectionLabel { title: "LOCK SCREEN" }

        SectionCard {
            SettingRow {
                label: "Privacy mode"
                hint: "Hide upcoming events, unread count & media on lock screen"
                type: "bool"
                value: Config.lockScreenPrivacy
                onChangedTo: (v) => Config.set("lockScreenPrivacy", v)
            }

            BaseDivider { subtle: true }

            SettingRow {
                label: "Allow power actions"
                type: "bool"
                value: Config.lockScreenAllowPowerActions
                onChangedTo: (v) => Config.set("lockScreenAllowPowerActions", v)
            }

            BaseDivider { subtle: true }

            SettingRow {
                label: "Lock grace period"
                type: "int"
                unit: "s"
                min: 0; max: 300; step: 5
                value: Config.lockScreenGraceSeconds
                onChangedTo: (v) => Config.set("lockScreenGraceSeconds", v)
                onEditFocusChanged: (ed, a) => pgs.root.setEditing(ed, a)
            }
        }
    }
}
