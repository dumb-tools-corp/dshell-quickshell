import QtQuick
import QtQuick.Layouts
import "../.."
import ".."

// Dsearch settings sub-pages: Folders, Search & Watcher, PDFs & Notes,
// Documents & Images, and Models & Resources (extracted from LauncherSettingsPanel.qml).
ColumnLayout {
    id: dsearchPages

    required property var panel
    readonly property var root: dsearchPages.panel

    visible: dsearchPages.root.isDsearchPage
    Layout.fillWidth: true
    spacing: 12

    // ========================================================================
    // PAGE: FOLDERS & EXCLUSIONS (DSEARCH)
    // ========================================================================
    ColumnLayout {
        visible: dsearchPages.root.page === "folders"
        Layout.fillWidth: true
        spacing: 12

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6
            SectionLabel { title: "INDEXED FOLDERS" }
            SectionCard {
                ListEditor {
                    label: "Folders to index"
                    hint: "dsearch scans these folders recursively"
                    placeholder: "~/Documents or /path/to/folder"
                    emptyText: "No folders configured"
                    shortenHome: true
                    items: dsearchPages.root.listFor("paths.roots")
                    enabled: dsearchPages.root.dsearchLoaded
                    onEditFocusChanged: (ed, active) => dsearchPages.root.setEditing(ed, active)
                    onAdded: (t) => dsearchPages.root.addToList("paths.roots", t, "path")
                    onRemoved: (t) => dsearchPages.root.removeFromList("paths.roots", t)
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6
            SectionLabel { title: "EXCLUSIONS" }
            SectionCard {
                ListEditor {
                    label: "Excluded folders"
                    hint: "Folder names skipped while indexing"
                    placeholder: "folder name, e.g. node_modules"
                    emptyText: "No excluded folders"
                    items: dsearchPages.root.listFor("search.excluded_directories")
                    enabled: dsearchPages.root.dsearchLoaded
                    onEditFocusChanged: (ed, active) => dsearchPages.root.setEditing(ed, active)
                    onAdded: (t) => dsearchPages.root.addToList("search.excluded_directories", t, "")
                    onRemoved: (t) => dsearchPages.root.removeFromList("search.excluded_directories", t)
                }
                Divider { subtle: true }
                ListEditor {
                    label: "Ignored file types"
                    hint: "Extensions skipped while indexing & hidden in launcher"
                    placeholder: "extension, e.g. tmp"
                    emptyText: "No ignored file types"
                    items: dsearchPages.root.listFor("search.excluded_extensions")
                    enabled: dsearchPages.root.dsearchLoaded
                    onEditFocusChanged: (ed, active) => dsearchPages.root.setEditing(ed, active)
                    onAdded: (t) => { dsearchPages.root.addToList("search.excluded_extensions", t, "ext"); dsearchPages.root.addToConfigList("launcherExcludedExtensions", t); }
                    onRemoved: (t) => { dsearchPages.root.removeFromList("search.excluded_extensions", t); dsearchPages.root.removeFromConfigList("launcherExcludedExtensions", t); }
                }
            }
        }
    }

    // ========================================================================
    // PAGE: SEARCH & WATCHER (DSEARCH)
    // ========================================================================
    ColumnLayout {
        visible: dsearchPages.root.page === "search"
        Layout.fillWidth: true
        spacing: 12

        DsearchSection {
            title: "SEARCH"
            rows: [
                { key: "indexing.embeddings_enabled", label: "Semantic & visual search", hint: "Index embeddings for meaning and image queries", type: "bool" },
                { key: "search.include_hidden", label: "Include hidden files", type: "bool" },
                { key: "search.default_limit", label: "Default result limit", type: "int", min: 1, max: 100, step: 1, def: 20 }
            ]
        }

        DsearchSection {
            title: "SCAN LIMITS"
            rows: [
                { key: "search.scan_max_depth", label: "Max folder depth", type: "int", min: 1, max: 32, step: 1, def: 12 },
                { key: "search.scan_max_results", label: "Max scan results", type: "int", min: 100, max: 100000, step: 500, def: 5000 }
            ]
        }

        DsearchSection {
            title: "FILE WATCHER"
            rows: [
                { key: "watch.debounce_ms", label: "Change debounce", type: "int", unit: "ms", min: 50, max: 5000, step: 50, def: 2000 },
                { key: "watch.poll_interval_ms", label: "Poll interval", type: "int", unit: "ms", min: 25, max: 2000, step: 25, def: 250 },
                { key: "watch.reconcile_interval_seconds", label: "Full rescan interval", type: "int", unit: "s", min: 5, max: 3600, step: 5, def: 900 }
            ]
        }
    }

    // ========================================================================
    // PAGE: PDFS & NOTES (DSEARCH)
    // ========================================================================
    ColumnLayout {
        visible: dsearchPages.root.page === "pdfnotes"
        Layout.fillWidth: true
        spacing: 12

        DsearchSection {
            title: "PDF DOCUMENTS"
            detail: dsearchPages.root.dsearchLoaded ? (dsearchPages.root.boolVal("indexing.pdf.enabled") ? "Enabled" : "Off") : ""
            gateKey: "indexing.pdf.enabled"
            rows: [
                { key: "indexing.pdf.enabled", label: "Index PDFs", type: "bool", isGate: true },
                { key: "indexing.pdf.ocr_scanned_pages", label: "OCR scanned pages", type: "bool" },
                { key: "indexing.pdf.page_limit", label: "PDF page limit", type: "int", min: 1, max: 5000, step: 100, def: 2000 }
            ]
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6
            SectionLabel {
                title: "HANDWRITTEN NOTES"
                detail: dsearchPages.root.dsearchLoaded ? (dsearchPages.root.boolVal("indexing.notes.enabled") ? "Enabled" : "Off") : ""
            }
            SectionCard {
                SettingRow {
                    label: "Index handwritten notes"
                    type: "bool"
                    enabled: dsearchPages.root.dsearchLoaded
                    value: dsearchPages.root.boolVal("indexing.notes.enabled")
                    onChangedTo: (v) => dsearchPages.root.writeSetting("indexing.notes.enabled", v)
                }
                Divider { subtle: true }
                SettingRow {
                    label: "OCR note pages"
                    type: "bool"
                    enabled: dsearchPages.root.dsearchLoaded && dsearchPages.root.boolVal("indexing.notes.enabled")
                    value: dsearchPages.root.boolVal("indexing.notes.ocr_pages")
                    onChangedTo: (v) => dsearchPages.root.writeSetting("indexing.notes.ocr_pages", v)
                }
                Divider { subtle: true }
                SettingRow {
                    label: "Note page limit"
                    type: "int"
                    min: 1; max: 2000; step: 50
                    enabled: dsearchPages.root.dsearchLoaded && dsearchPages.root.boolVal("indexing.notes.enabled")
                    value: dsearchPages.root.numVal("indexing.notes.page_limit", 200)
                    onEditFocusChanged: (ed, active) => dsearchPages.root.setEditing(ed, active)
                    onChangedTo: (v) => dsearchPages.root.writeSetting("indexing.notes.page_limit", v)
                }
                Divider { subtle: true }
                TextRow {
                    label: "Note converter"
                    hint: "Program that extracts text from note pages"
                    placeholder: "scrvn2write"
                    value: dsearchPages.root.strVal("indexing.notes.binary")
                    enabled: dsearchPages.root.dsearchLoaded && dsearchPages.root.boolVal("indexing.notes.enabled")
                    onEditFocusChanged: (ed, active) => dsearchPages.root.setEditing(ed, active)
                    onCommitted: (v) => dsearchPages.root.writeSetting("indexing.notes.binary", v)
                }
                Divider { subtle: true }
                ListEditor {
                    label: "Note file types"
                    hint: "Extensions treated as handwritten notes"
                    placeholder: "extension, e.g. xopp"
                    emptyText: "No note extensions configured"
                    items: dsearchPages.root.listFor("indexing.notes.extensions")
                    enabled: dsearchPages.root.dsearchLoaded && dsearchPages.root.boolVal("indexing.notes.enabled")
                    onEditFocusChanged: (ed, active) => dsearchPages.root.setEditing(ed, active)
                    onAdded: (t) => dsearchPages.root.addToList("indexing.notes.extensions", t, "ext")
                    onRemoved: (t) => dsearchPages.root.removeFromList("indexing.notes.extensions", t)
                }
            }
        }
    }

    // ========================================================================
    // PAGE: DOCUMENTS & IMAGES (DSEARCH)
    // ========================================================================
    ColumnLayout {
        visible: dsearchPages.root.page === "media"
        Layout.fillWidth: true
        spacing: 12

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6
            SectionLabel {
                title: "DOCUMENTS"
                detail: dsearchPages.root.dsearchLoaded ? (dsearchPages.root.boolVal("indexing.documents.enabled") ? "Enabled" : "Off") : ""
            }
            SectionCard {
                SettingRow {
                    label: "Index documents"
                    type: "bool"
                    enabled: dsearchPages.root.dsearchLoaded
                    value: dsearchPages.root.boolVal("indexing.documents.enabled")
                    onChangedTo: (v) => dsearchPages.root.writeSetting("indexing.documents.enabled", v)
                }
                Divider { subtle: true }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    opacity: (dsearchPages.root.dsearchLoaded && dsearchPages.root.boolVal("indexing.documents.enabled")) ? 1.0 : 0.45

                    Text {
                        text: "Enabled formats"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.foreground
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 5

                        Repeater {
                            model: [
                                { key: "indexing.documents.epub", label: "EPUB" },
                                { key: "indexing.documents.docx", label: "DOCX" },
                                { key: "indexing.documents.pptx", label: "PPTX" },
                                { key: "indexing.documents.xlsx", label: "XLSX" },
                                { key: "indexing.documents.odf",  label: "ODF" }
                            ]
                            delegate: Rectangle {
                                id: fmtPill
                                required property var modelData
                                readonly property bool active: dsearchPages.root.boolVal(modelData.key)
                                readonly property bool canTap: dsearchPages.root.dsearchLoaded && dsearchPages.root.boolVal("indexing.documents.enabled")

                                Layout.fillWidth: true
                                implicitHeight: Theme.sf(26)
                                radius: Config.cornerRadius
                                color: active
                                    ? Theme.primary
                                    : (fmtM.containsMouse && canTap ? Theme.surface_variant : Theme.surface)
                                border.width: 1
                                border.color: active ? Theme.primary : Theme.outline_variant
                                Accessible.role: Accessible.CheckBox
                                Accessible.checked: active
                                Accessible.name: modelData.label + " documents"

                                Behavior on color { ColorAnimation { duration: 100 } }

                                Text {
                                    anchors.centerIn: parent
                                    text: fmtPill.modelData.label
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(10)
                                    font.bold: fmtPill.active
                                    color: fmtPill.active ? Theme.on_primary : Theme.foreground
                                }

                                MouseArea {
                                    id: fmtM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: fmtPill.canTap
                                    cursorShape: fmtPill.canTap ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: dsearchPages.root.writeSetting(fmtPill.modelData.key, !fmtPill.active)
                                }
                            }
                        }
                    }
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6
            SectionLabel {
                title: "IMAGES"
                detail: dsearchPages.root.dsearchLoaded ? (dsearchPages.root.boolVal("indexing.images.enabled") ? "Enabled" : "Off") : ""
            }
            SectionCard {
                DsearchRowRepeater {
                    gateKey: "indexing.images.enabled"
                    rows: [
                        { key: "indexing.images.enabled", label: "Index images", type: "bool", isGate: true },
                        { key: "indexing.images.ocr", label: "OCR images", type: "bool" },
                        { key: "indexing.images.min_dimension", label: "Min dimension", type: "int", unit: "px", min: 16, max: 4096, step: 16, def: 128 },
                        { key: "indexing.images.min_file_bytes", label: "Min file size", type: "int", unit: "KB", min: 1, max: 1048576, step: 1, scale: 1024, def: 10240 },
                        { key: "indexing.images.max_file_bytes", label: "Max file size", type: "int", unit: "MB", min: 1, max: 1024, step: 1, scale: 1048576, def: 26214400 },
                        { key: "indexing.images.batch_size", label: "Batch size", type: "int", min: 1, max: 4, step: 1, def: 2 }
                    ]
                }
                Divider { subtle: true }
                ListEditor {
                    label: "Excluded image folders"
                    hint: "Folder names ignored by image indexing"
                    placeholder: "folder name, e.g. icons"
                    emptyText: "No folders skipped"
                    items: dsearchPages.root.listFor("indexing.images.excluded_directories")
                    enabled: dsearchPages.root.dsearchLoaded && dsearchPages.root.boolVal("indexing.images.enabled")
                    onEditFocusChanged: (ed, active) => dsearchPages.root.setEditing(ed, active)
                    onAdded: (t) => dsearchPages.root.addToList("indexing.images.excluded_directories", t, "")
                    onRemoved: (t) => dsearchPages.root.removeFromList("indexing.images.excluded_directories", t)
                }
            }
        }
    }

    // ========================================================================
    // PAGE: MODELS & RESOURCES (DSEARCH)
    // ========================================================================
    ColumnLayout {
        visible: dsearchPages.root.page === "models"
        Layout.fillWidth: true
        spacing: 12

        DsearchSection {
            title: "RESOURCES"
            rows: [
                { key: "resources.pause_on_battery", label: "Pause on battery", type: "bool" },
                { key: "resources.ionice_idle", label: "Idle disk priority", type: "bool" },
                { key: "models.inference_threads", label: "Inference threads", type: "int", min: 1, max: 8, step: 1, def: 2 },
                { key: "resources.max_inference_threads", label: "Max inference threads", type: "int", min: 1, max: 8, step: 1, def: 2 },
                { key: "resources.max_workers", label: "Max workers", type: "int", min: 1, max: 8, step: 1, def: 1 },
                { key: "resources.nice_level", label: "CPU nice level", type: "int", min: 0, max: 19, step: 1, def: 19 },
                { key: "resources.max_cpu_load_per_core", label: "Max CPU load / core", type: "real", min: 0, max: 10, step: 0.05, def: 0.5 },
                { key: "resources.model_idle_timeout_seconds", label: "Model idle timeout", type: "int", unit: "s", min: 0, max: 86400, step: 30, def: 30 }
            ]
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6
            SectionLabel { title: "OCR MODELS" }
            SectionCard {
                Repeater {
                    model: [
                        { key: "models.ocr_printed", label: "Printed OCR model", hint: "Model directory under the models folder (models.ocr_printed)", placeholder: "ppocr" },
                        { key: "models.ocr_handwriting", label: "Handwriting OCR model", hint: "Model directory under the models folder (models.ocr_handwriting)", placeholder: "ppocr-handwriting" },
                        { key: "models.ocr_formula", label: "Formula OCR model", hint: "Model file under the models folder (models.ocr_formula)", placeholder: "texo-distill-f16.gguf" }
                    ]
                    delegate: ColumnLayout {
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        spacing: 8
                        Divider { subtle: true; visible: index > 0 }
                        TextRow {
                            label: modelData.label
                            hint: modelData.hint
                            placeholder: modelData.placeholder
                            value: dsearchPages.root.strVal(modelData.key)
                            enabled: dsearchPages.root.dsearchLoaded
                            onEditFocusChanged: (ed, active) => dsearchPages.root.setEditing(ed, active)
                            onCommitted: (v) => dsearchPages.root.writeSetting(modelData.key, v)
                        }
                    }
                }
            }
        }
    }

    // ========================================================================
    // INTERNAL DSEARCH REPEATER & SECTION HELPERS
    // ========================================================================
    component DsearchRowRepeater: Repeater {
        id: rep
        property string gateKey: ""
        property var rows: []
        model: rep.rows
        delegate: ColumnLayout {
            required property var modelData
            required property int index
            Layout.fillWidth: true
            spacing: 8

            Divider { subtle: true; visible: index > 0 }

            SettingRow {
                label: modelData.label
                hint: modelData.hint || ""
                type: modelData.type
                unit: modelData.unit || ""
                min: modelData.min !== undefined ? modelData.min : 0
                max: modelData.max !== undefined ? modelData.max : 0
                step: modelData.step !== undefined ? modelData.step : 1
                scale: modelData.scale !== undefined ? modelData.scale : 1
                enabled: dsearchPages.root.dsearchLoaded && (rep.gateKey === "" || !!modelData.isGate || dsearchPages.root.boolVal(rep.gateKey))
                value: modelData.type === "bool"
                    ? dsearchPages.root.boolVal(modelData.key)
                    : dsearchPages.root.numVal(modelData.key, modelData.def !== undefined ? modelData.def : min)
                onEditFocusChanged: (ed, active) => dsearchPages.root.setEditing(ed, active)
                onChangedTo: (v) => dsearchPages.root.writeSetting(modelData.key, v)
            }
        }
    }

    component DsearchSection: ColumnLayout {
        id: sec
        property string title: ""
        property string detail: ""
        property string gateKey: ""
        property var rows: []
        Layout.fillWidth: true
        spacing: 6

        SectionLabel {
            title: sec.title
            detail: sec.detail
        }
        SectionCard {
            DsearchRowRepeater {
                gateKey: sec.gateKey
                rows: sec.rows
            }
        }
    }
}
