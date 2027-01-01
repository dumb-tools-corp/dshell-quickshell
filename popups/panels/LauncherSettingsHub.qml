import QtQuick
import QtQuick.Layouts
import "../.."
import ".."

// Grouped hub view for Launcher & dsearch settings (extracted from LauncherSettingsPanel.qml).
ColumnLayout {
    id: hub

    required property var panel
    readonly property var root: hub.panel

    visible: hub.root.page === ""
    Layout.fillWidth: true
    spacing: 12

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        BaseSectionLabel {
            title: "LAUNCHER"
            detail: "settings.json"
        }

        SectionCard {
            NavRow {
                glyph: "search"
                title: "General"
                shortcut: "G"
                shortcutActive: hub.root.active && hub.root.page === "" && !hub.root.editingText
                subtitle: (Config.launcherCollapsible ? "Collapsible" : "Always expanded") + " · " + hub.root.searchHost()
                onClicked: hub.root.navigate("launcher")
            }
            BaseDivider { subtle: true }
            NavRow {
                glyph: "external-link"
                title: "Opening Files"
                shortcut: "O"
                shortcutActive: hub.root.active && hub.root.page === "" && !hub.root.editingText
                subtitle: hub.root.editorSummary()
                onClicked: hub.root.navigate("open")
            }
            BaseDivider { subtle: true }
            NavRow {
                glyph: "filter"
                title: "Result Filters"
                shortcut: "R"
                shortcutActive: hub.root.active && hub.root.page === "" && !hub.root.editingText
                subtitle: hub.root.filterSummary()
                onClicked: hub.root.navigate("filters")
            }
            BaseDivider { subtle: true }
            NavRow {
                glyph: "bolt"
                title: "Bangs (!)"
                shortcut: "B"
                shortcutActive: hub.root.active && hub.root.page === "" && !hub.root.editingText
                subtitle: hub.root.bangCount + " active · add, edit & delete !bangs"
                onClicked: hub.root.navigate("bangs")
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        BaseSectionLabel {
            title: "SEARCH & INDEXING"
            detail: hub.root.dsearchLoaded ? "dsearch" : (hub.root.dsearchError.length > 0 ? "Offline" : "Loading…")
            detailColor: hub.root.dsearchError.length > 0 ? Theme.error : Theme.outline
        }

        SectionCard {
            NavRow {
                glyph: "folder"
                title: "Folders & Exclusions"
                shortcut: "F"
                shortcutActive: hub.root.active && hub.root.page === "" && !hub.root.editingText
                subtitle: hub.root.dsearchLoaded
                    ? (hub.root.listFor("paths.roots").length + " folders · " + hub.root.listFor("search.excluded_directories").length + " excluded")
                    : "Loading…"
                onClicked: hub.root.navigate("folders")
            }
            BaseDivider { subtle: true }
            NavRow {
                glyph: "file-search"
                title: "Search & Watcher"
                shortcut: "S"
                shortcutActive: hub.root.active && hub.root.page === "" && !hub.root.editingText
                subtitle: hub.root.dsearchLoaded
                    ? ("Limit " + hub.root.numVal("search.default_limit", 20)
                       + " · " + (hub.root.boolVal("indexing.embeddings_enabled") ? "Semantic" : "Lexical")
                       + " · " + hub.root.numVal("watch.debounce_ms", 2000) + "ms")
                    : "Loading…"
                onClicked: hub.root.navigate("search")
            }
            BaseDivider { subtle: true }
            NavRow {
                glyph: "file-text"
                title: "PDFs & Notes"
                shortcut: "P"
                shortcutActive: hub.root.active && hub.root.page === "" && !hub.root.editingText
                subtitle: hub.root.dsearchLoaded
                    ? ("PDF " + (hub.root.boolVal("indexing.pdf.enabled") ? (hub.root.boolVal("indexing.pdf.ocr_scanned_pages") ? "OCR" : "on") : "off")
                       + " · Notes " + (hub.root.boolVal("indexing.notes.enabled") ? (hub.root.boolVal("indexing.notes.ocr_pages") ? "OCR" : "on") : "off"))
                    : "Loading…"
                onClicked: hub.root.navigate("pdfnotes")
            }
            BaseDivider { subtle: true }
            NavRow {
                glyph: "image"
                title: "Documents & Images"
                shortcut: "D"
                shortcutActive: hub.root.active && hub.root.page === "" && !hub.root.editingText
                subtitle: hub.root.dsearchLoaded
                    ? ("Docs " + (hub.root.boolVal("indexing.documents.enabled") ? "on" : "off")
                       + " · Images " + (hub.root.boolVal("indexing.images.enabled") ? (hub.root.boolVal("indexing.images.ocr") ? "OCR" : "on") : "off"))
                    : "Loading…"
                onClicked: hub.root.navigate("media")
            }
            BaseDivider { subtle: true }
            NavRow {
                glyph: "cpu"
                title: "Models & Resources"
                shortcut: "M"
                shortcutActive: hub.root.active && hub.root.page === "" && !hub.root.editingText
                subtitle: hub.root.dsearchLoaded
                    ? (hub.root.numVal("models.inference_threads", 2) + " threads"
                       + (hub.root.boolVal("resources.pause_on_battery") ? " · Battery pause" : ""))
                    : "Loading…"
                onClicked: hub.root.navigate("models")
            }
        }
    }
}
