import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Launcher-side settings sub-pages: General, Opening Files, and Result Filters
// (extracted from LauncherSettingsPanel.qml).
ColumnLayout {
    id: launcherPages

    required property var panel
    readonly property var root: launcherPages.panel

    visible: launcherPages.root.page === "launcher"
          || launcherPages.root.page === "open"
          || launcherPages.root.page === "filters"
    Layout.fillWidth: true
    spacing: 12

    // ========================================================================
    // PAGE: GENERAL (LAUNCHER)
    // ========================================================================
    ColumnLayout {
        visible: launcherPages.root.page === "launcher"
        Layout.fillWidth: true
        spacing: 12

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6
            BaseSectionLabel { title: "BEHAVIOUR" }
            SectionCard {
                SettingRow {
                    label: "Collapsible launcher"
                    hint: "Show only the search bar until you type or navigate"
                    type: "bool"
                    value: Config.launcherCollapsible
                    onChangedTo: (v) => Config.set("launcherCollapsible", v)
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6
            BaseSectionLabel { title: "WEB SEARCH" }
            SectionCard {
                GridLayout {
                    Layout.fillWidth: true
                    columns: 3
                    columnSpacing: 6
                    rowSpacing: 6

                    Repeater {
                        model: [
                            { label: "DuckDuckGo", icon: "duckduckgo.svg", url: "https://duckduckgo.com/?q=" },
                            { label: "Google",     icon: "google.svg",     url: "https://www.google.com/search?q=" },
                            { label: "Brave",      icon: "brave.svg",      url: "https://search.brave.com/search?q=" },
                            { label: "Startpage",  icon: "startpage.svg",  url: "https://www.startpage.com/do/search?q=" },
                            { label: "Kagi",       icon: "kagi.svg",       url: "https://kagi.com/search?q=" },
                            { label: "Perplexity", icon: "perplexity.svg", url: "https://www.perplexity.ai/search?q=" }
                        ]
                        delegate: Rectangle {
                            id: engCard
                            required property var modelData
                            readonly property bool sel: String(Config.launcherSearchUrl || "").trim() === engCard.modelData.url

                            Layout.fillWidth: true
                            implicitHeight: 68
                            radius: Theme.controlRadius
                            color: sel ? Theme.primaryContainer
                                       : (engM.containsMouse ? Theme.surfaceContainerHighest : Theme.surface)
                            border.width: sel ? 2 : 1
                            border.color: sel ? Theme.primary
                                              : (engM.containsMouse ? Theme.alpha(Theme.primary, 0.55) : Theme.outline_variant)
                            Accessible.role: Accessible.RadioButton
                            Accessible.checked: sel
                            Accessible.name: engCard.modelData.label + " search engine"

                            Behavior on color { ColorAnimation { duration: Theme.durationFaster } }
                            Behavior on border.color { ColorAnimation { duration: Theme.durationFaster } }

                            // Selected check badge
                            Rectangle {
                                visible: engCard.sel
                                anchors.top: parent.top
                                anchors.right: parent.right
                                anchors.topMargin: 4
                                anchors.rightMargin: 4
                                width: 14
                                height: 14
                                radius: Theme.radiusPill
                                color: Theme.primary

                                BaseIcon {
                                    anchors.centerIn: parent
                                    icon: "check"
                                    size: Theme.sf(10)
                                    color: Theme.on_primary
                                }
                            }

                            ColumnLayout {
                                anchors.centerIn: parent
                                width: parent.width - 10
                                spacing: 5

                                Item {
                                    Layout.alignment: Qt.AlignHCenter
                                    width: 24
                                    height: 24

                                    Image {
                                        id: engIcon
                                        anchors.fill: parent
                                        source: launcherPages.root.page === "launcher"
                                            ? ("file://" + Quickshell.shellPath("assets/search-engines/" + engCard.modelData.icon))
                                            : ""
                                        sourceSize: Qt.size(48, 48)
                                        fillMode: Image.PreserveAspectFit
                                        smooth: true
                                        mipmap: true
                                        asynchronous: true
                                        cache: true
                                        visible: status === Image.Ready
                                    }

                                    BaseIcon {
                                        anchors.centerIn: parent
                                        visible: !engIcon.visible
                                        icon: "globe"
                                        size: Theme.sf(18)
                                        color: engCard.sel ? Theme.primary : Theme.fg3
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    text: engCard.modelData.label
                                    elide: Text.ElideRight
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(10)
                                    font.bold: engCard.sel
                                    color: Theme.foreground
                                }
                            }

                            MouseArea {
                                id: engM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Config.set("launcherSearchUrl", engCard.modelData.url)
                            }
                        }
                    }
                }
                BaseDivider { subtle: true }
                TextRow {
                    label: "Custom search URL"
                    hint: "The search query is appended to this address"
                    placeholder: "https://duckduckgo.com/?q="
                    value: Config.launcherSearchUrl
                    onEditFocusChanged: (ed, active) => launcherPages.root.setEditing(ed, active)
                    onCommitted: (v) => Config.set("launcherSearchUrl", v)
                }
            }
        }
    }

    // ========================================================================
    // PAGE: OPENING FILES
    // ========================================================================
    ColumnLayout {
        visible: launcherPages.root.page === "open"
        Layout.fillWidth: true
        spacing: 12

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6
            BaseSectionLabel { title: "TEXT EDITOR" }
            SectionCard {
                SettingRow {
                    label: "Run editor in terminal"
                    type: "bool"
                    value: Config.launcherEditorInTerminal
                    onChangedTo: (v) => Config.set("launcherEditorInTerminal", v)
                }
                BaseDivider { subtle: true }
                TextRow {
                    label: "Editor command"
                    hint: "Used for Ctrl+E and line matches · placeholders: {file} {line}"
                    placeholder: "nvim +{line} {file}"
                    value: Config.launcherEditorCmd
                    onEditFocusChanged: (ed, active) => launcherPages.root.setEditing(ed, active)
                    onCommitted: (v) => Config.set("launcherEditorCmd", v)
                }
                BaseDivider { subtle: true }
                TextRow {
                    label: "Terminal command"
                    hint: "Used when editor runs in a terminal and for Open Terminal Here"
                    placeholder: "ghostty"
                    value: Config.terminalCmd
                    onEditFocusChanged: (ed, active) => launcherPages.root.setEditing(ed, active)
                    onCommitted: (v) => Config.set("terminalCmd", v)
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6
            BaseSectionLabel { title: "PDF VIEWER" }
            SectionCard {
                TextRow {
                    label: "PDF viewer command"
                    hint: "Leave empty for system default · placeholders: {file} {page} {find}"
                    placeholder: "System default (xdg-mime)"
                    value: Config.launcherPdfViewerCmd
                    onEditFocusChanged: (ed, active) => launcherPages.root.setEditing(ed, active)
                    onCommitted: (v) => Config.set("launcherPdfViewerCmd", v)
                }
            }
        }
    }

    // ========================================================================
    // PAGE: RESULT FILTERS
    // ========================================================================
    ColumnLayout {
        visible: launcherPages.root.page === "filters"
        Layout.fillWidth: true
        spacing: 12

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6
            BaseSectionLabel { title: "EXTENSION FILTERS"; detail: "Instant UI filter" }
            SectionCard {
                ListEditor {
                    label: "Hidden file types"
                    hint: "Results with these extensions are never shown"
                    placeholder: "extension, e.g. tmp"
                    emptyText: "No extensions hidden"
                    items: Array.isArray(Config.launcherExcludedExtensions) ? Config.launcherExcludedExtensions : []
                    onEditFocusChanged: (ed, active) => launcherPages.root.setEditing(ed, active)
                    onAdded: (t) => launcherPages.root.addToConfigList("launcherExcludedExtensions", t)
                    onRemoved: (t) => launcherPages.root.removeFromConfigList("launcherExcludedExtensions", t)
                }
                BaseDivider { subtle: true }
                ListEditor {
                    label: "Only show these file types"
                    hint: "Empty means every type that is not hidden"
                    placeholder: "extension, e.g. pdf"
                    emptyText: "Empty — showing all non-hidden file types"
                    items: Array.isArray(Config.launcherAllowedExtensions) ? Config.launcherAllowedExtensions : []
                    onEditFocusChanged: (ed, active) => launcherPages.root.setEditing(ed, active)
                    onAdded: (t) => launcherPages.root.addToConfigList("launcherAllowedExtensions", t)
                    onRemoved: (t) => launcherPages.root.removeFromConfigList("launcherAllowedExtensions", t)
                }
            }
        }
    }
}
