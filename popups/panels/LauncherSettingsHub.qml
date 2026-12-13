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

        SectionLabel {
            title: "LAUNCHER"
            detail: "settings.json"
        }

        SectionCard {
            NavRow {
                glyph: "󰍉"
                title: "General"
                subtitle: (Config.launcherCollapsible ? "Collapsible" : "Always expanded") + " · " + hub.root.searchHost()
                onClicked: hub.root.navigate("launcher")
            }
            Divider { subtle: true }
            NavRow {
                glyph: "󰏌"
                title: "Opening Files"
                subtitle: hub.root.editorSummary()
                onClicked: hub.root.navigate("open")
            }
            Divider { subtle: true }
            NavRow {
                glyph: "󰈲"
                title: "Result Filters"
                subtitle: hub.root.filterSummary()
                onClicked: hub.root.navigate("filters")
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        SectionLabel {
            title: "SEARCH & INDEXING"
            detail: hub.root.dsearchLoaded ? "dsearch" : (hub.root.dsearchError.length > 0 ? "Offline" : "Loading…")
            detailColor: hub.root.dsearchError.length > 0 ? Theme.error : Theme.outline
        }

        SectionCard {
            NavRow {
                glyph: "󰉋"
                title: "Folders & Exclusions"
                subtitle: hub.root.dsearchLoaded
                    ? (hub.root.listFor("paths.roots").length + " folders · " + hub.root.listFor("search.excluded_directories").length + " excluded")
                    : "Loading…"
                onClicked: hub.root.navigate("folders")
            }
            Divider { subtle: true }
            NavRow {
                glyph: "󰜏"
                title: "Search & Watcher"
                subtitle: hub.root.dsearchLoaded
                    ? ("Limit " + hub.root.numVal("search.default_limit", 20)
                       + " · " + (hub.root.boolVal("indexing.embeddings_enabled") ? "Semantic" : "Lexical")
                       + " · " + hub.root.numVal("watch.debounce_ms", 2000) + "ms")
                    : "Loading…"
                onClicked: hub.root.navigate("search")
            }
            Divider { subtle: true }
            NavRow {
                glyph: "󰈙"
                title: "PDFs & Notes"
                subtitle: hub.root.dsearchLoaded
                    ? ("PDF " + (hub.root.boolVal("indexing.pdf.enabled") ? (hub.root.boolVal("indexing.pdf.ocr_scanned_pages") ? "OCR" : "on") : "off")
                       + " · Notes " + (hub.root.boolVal("indexing.notes.enabled") ? (hub.root.boolVal("indexing.notes.ocr_pages") ? "OCR" : "on") : "off"))
                    : "Loading…"
                onClicked: hub.root.navigate("pdfnotes")
            }
            Divider { subtle: true }
            NavRow {
                glyph: "󰋩"
                title: "Documents & Images"
                subtitle: hub.root.dsearchLoaded
                    ? ("Docs " + (hub.root.boolVal("indexing.documents.enabled") ? "on" : "off")
                       + " · Images " + (hub.root.boolVal("indexing.images.enabled") ? (hub.root.boolVal("indexing.images.ocr") ? "OCR" : "on") : "off"))
                    : "Loading…"
                onClicked: hub.root.navigate("media")
            }
            Divider { subtle: true }
            NavRow {
                glyph: "󰍛"
                title: "Models & Resources"
                subtitle: hub.root.dsearchLoaded
                    ? (hub.root.numVal("models.inference_threads", 2) + " threads"
                       + (hub.root.boolVal("resources.pause_on_battery") ? " · Battery pause" : ""))
                    : "Loading…"
                onClicked: hub.root.navigate("models")
            }
        }
    }

    component NavRow: Rectangle {
        id: nav
        property string glyph: "󰍉"
        property string title: ""
        property string subtitle: ""
        signal clicked()

        Layout.fillWidth: true
        implicitHeight: Theme.sf(42)
        radius: Theme.controlRadius
        color: navM.containsMouse ? Theme.alpha(Theme.foreground, 0.06) : "transparent"
        Accessible.role: Accessible.Button
        Accessible.name: nav.subtitle.length > 0 ? (nav.title + ", " + nav.subtitle) : nav.title

        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 6
            anchors.rightMargin: 6
            spacing: 10

            Rectangle {
                Layout.preferredWidth: Theme.sf(30)
                Layout.preferredHeight: Theme.sf(30)
                radius: Theme.isExpressive ? Math.round(Theme.sf(30) / 2) : Theme.controlRadius
                color: Theme.isExpressive ? Theme.primaryContainer : Theme.surface
                border.width: Theme.isExpressive ? 0 : 1
                border.color: Theme.outline_variant

                Text {
                    anchors.centerIn: parent
                    text: nav.glyph
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(14)
                    color: Theme.isExpressive ? Theme.onPrimaryContainer : Theme.primary
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    Layout.fillWidth: true
                    text: nav.title
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                    color: Theme.foreground
                }
                Text {
                    visible: nav.subtitle.length > 0
                    Layout.fillWidth: true
                    text: nav.subtitle
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                    color: Theme.on_surface_variant
                }
            }

            Text {
                text: Theme.icon("󰅂")
                font.family: Theme.iconFontFor("󰅂")
                font.pixelSize: Theme.sf(15)
                color: navM.containsMouse ? Theme.foreground : Theme.outline
            }
        }

        MouseArea {
            id: navM
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: nav.clicked()
        }
    }
}
