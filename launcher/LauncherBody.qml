import QtQuick
import QtQuick.Layouts
import ".."

// Main content body for Launcher (ListView, Emoji Grid, Wallpaper Picker,
// Widgets View, Widget Data Inspector, Empty State, and lazy PreviewPane).
RowLayout {
    id: body

    property var results: []
    property int selected: 0
    property string query: ""
    property bool grid: false
    property bool wallpaperGrid: false
    property bool widgetsMode: false
    property bool widgetDataMode: false
    property bool showPreview: false
    property var previewData: ({ kind: "none", key: "" })
    property string emptyText: "No results"
    property var highlightFn: null
    property var iconSrcFn: null

    property bool widgetDataCtxOpen: false
    property string widgetDataCtxTitle: ""
    property var widgetDataCtxActions: []
    property int widgetDataCtxIndex: 0

    readonly property alias widgetsViewItem: widgetsViewLoader.item
    readonly property alias widgetDataViewItem: widgetDataPane.viewItem

    signal itemHovered(int idx)
    signal itemActivated(var item, int actIdx)
    signal itemContextRequested(int idx)
    signal gridColsChanged(int cols)
    signal wallGridColsChanged(int cols)
    signal widgetDataContextRequested(string title, var actions)
    signal widgetDataContextClosed()
    signal widgetDataContextIndexHovered(int idx)
    signal widgetDataContextActionTriggered(var action)

    function ensureVisible(idx) {
        if (body.wallpaperGrid) {
            if (wallGridLoader.item) wallGridLoader.item.ensureVisible(idx);
        } else if (body.grid) {
            gridView.positionViewAtIndex(idx, GridView.Contain);
        } else if (idx === 0) {
            listView.positionViewAtBeginning();
        } else {
            listView.positionViewAtIndex(idx, ListView.Contain);
        }
    }

    spacing: 0

    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true

        ListView {
            id: listView
            anchors.fill: parent
            anchors.margins: 6
            visible: !body.grid && !body.wallpaperGrid && !body.widgetsMode && !body.widgetDataMode && body.results.length > 0
            clip: true
            model: body.results
            boundsBehavior: Flickable.StopAtBounds
            reuseItems: false

            delegate: ResultDelegate {
                width: listView.width
                selectedIndex: body.selected
                showSectionHeader: index === 0 || !body.results[index - 1] || !modelData || body.results[index - 1].section !== modelData.section
                highlightFn: body.highlightFn
                iconSrcFn: body.iconSrcFn
                onHovered: (rowIndex) => body.itemHovered(rowIndex)
                onActivated: (item) => body.itemActivated(item, 0)
                onContextRequested: (rowIndex) => body.itemContextRequested(rowIndex)
            }
        }

        LauncherEmojiGrid {
            id: gridView
            anchors.fill: parent
            anchors.margins: 8
            visible: body.grid && !body.wallpaperGrid && body.results.length > 0
            model: body.results
            selectedIndex: body.selected
            onColsChanged: (cols) => body.gridColsChanged(cols)
            onItemHovered: (idx) => body.itemHovered(idx)
            onItemActivated: (item) => body.itemActivated(item, 0)
            onItemContextRequested: (idx) => body.itemContextRequested(idx)
        }

        // ---- Integrated Wallpaper Picker Grid (lazy-loaded)
        Loader {
            id: wallGridLoader
            anchors.fill: parent
            anchors.margins: 8
            active: body.wallpaperGrid
            visible: body.wallpaperGrid && body.results.length > 0
            sourceComponent: WallpaperPickerView {
                anchors.fill: parent
                items: body.wallpaperGrid ? body.results : []
                selectedIndex: body.selected
                onWidthChanged: body.wallGridColsChanged(cols)
                onItemHovered: (idx) => body.itemHovered(idx)
                onItemActivated: (item, actIdx) => body.itemActivated(item, actIdx)
                onItemContextRequested: (idx) => body.itemContextRequested(idx)
            }
        }

        // ---- Integrated Desktop Widgets View (same 760x520 Launcher frame; lazy-loaded)
        Loader {
            id: widgetsViewLoader
            anchors.fill: parent
            active: body.widgetsMode
            visible: body.widgetsMode
            sourceComponent: WidgetsView {
                anchors.fill: parent
                searchQuery: body.widgetsMode ? body.query : ""
            }
        }

        // ---- Integrated Agnostic Widget Data Inspector View
        LauncherWidgetDataPane {
            id: widgetDataPane
            anchors.fill: parent
            visible: body.widgetDataMode
            active: body.widgetDataMode
            searchQuery: body.query
            ctxOpen: body.widgetDataCtxOpen
            ctxTitle: body.widgetDataCtxTitle
            ctxActions: body.widgetDataCtxActions
            ctxIndex: body.widgetDataCtxIndex
            onContextRequested: (title, actions) => body.widgetDataContextRequested(title, actions)
            onContextClosed: body.widgetDataContextClosed()
            onContextIndexHovered: (idx) => body.widgetDataContextIndexHovered(idx)
            onContextActionTriggered: (act) => body.widgetDataContextActionTriggered(act)
        }

        Text {
            anchors.centerIn: parent
            visible: !body.widgetsMode && !body.widgetDataMode && body.results.length === 0
            horizontalAlignment: Text.AlignHCenter
            text: body.emptyText
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize
        }
    }

    // ---- modular preview pane (lazy-loaded: file/image/note/OCR/web)
    Loader {
        id: previewPaneLoader
        active: body.showPreview
        visible: body.showPreview
        Layout.preferredWidth: 295
        Layout.fillHeight: true
        sourceComponent: PreviewPane {
            anchors.fill: parent
            previewData: body.previewData
        }
    }
}
