import QtQuick
import QtQuick.Layouts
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
            SectionLabel { title: "BEHAVIOUR" }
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
            SectionLabel { title: "WEB SEARCH" }
            SectionCard {
                TextRow {
                    label: "Search engine URL"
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
            SectionLabel { title: "TEXT EDITOR" }
            SectionCard {
                SettingRow {
                    label: "Run editor in terminal"
                    type: "bool"
                    value: Config.launcherEditorInTerminal
                    onChangedTo: (v) => Config.set("launcherEditorInTerminal", v)
                }
                Divider { subtle: true }
                TextRow {
                    label: "Editor command"
                    hint: "Used for Ctrl+E and line matches · placeholders: {file} {line}"
                    placeholder: "nvim +{line} {file}"
                    value: Config.launcherEditorCmd
                    onEditFocusChanged: (ed, active) => launcherPages.root.setEditing(ed, active)
                    onCommitted: (v) => Config.set("launcherEditorCmd", v)
                }
                Divider { subtle: true }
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
            SectionLabel { title: "PDF VIEWER" }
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
            SectionLabel { title: "EXTENSION FILTERS"; detail: "Instant UI filter" }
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
                Divider { subtle: true }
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
