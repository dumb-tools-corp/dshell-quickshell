import QtQuick
import QtQuick.Layouts
import ".."

RowLayout {
    id: footer

    property bool widgetDataMode: false
    property bool widgetsMode: false
    property bool wallpaperGrid: false
    property bool grid: false
    property string mode: "all"
    property int resultsCount: 0
    property bool fileIndexing: false
    property bool imageIndexing: false
    property var currentItem: null

    signal toggleWidgetDataRequested()
    signal openSettingsRequested()

    Layout.fillWidth: true
    Layout.preferredHeight: 36
    Layout.leftMargin: 16
    Layout.rightMargin: 16
    spacing: 14

    Text {
        Layout.fillWidth: true
        elide: Text.ElideRight
        text: footer.widgetDataMode
              ? "Widget data · right-click for options · Esc Close"
              : (footer.widgetsMode
              ? "Widgets · right-click for options · Esc Close"
              : (footer.wallpaperGrid
              ? (footer.resultsCount + " wallpapers · right-click Options · R Random · ^T " + (Theme.isDark ? "Light" : "Dark") + " · / Search")
              : (footer.grid && footer.currentItem ? (footer.currentItem.glyph + "  " + footer.currentItem.title)
              : (footer.resultsCount + (footer.resultsCount === 1 ? " result" : " results")
                 + (footer.fileIndexing ? " · indexing…" : (footer.imageIndexing ? " · indexing images…" : ""))))))
        color: Theme.on_surface_variant
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
    }
    Text {
        visible: footer.currentItem !== null
        text: "↵  " + (footer.currentItem ? footer.currentItem.actions[0].label : "")
        color: Theme.on_surface
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
    }
    Text {
        visible: footer.currentItem !== null && footer.currentItem.actions.length > 1
        text: "⌃B  Options"
        color: Theme.on_surface_variant
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
    }
    Text {
        visible: footer.mode !== "dmenu"
        text: "󰆼  Widget Data"
        color: (footer.widgetDataMode || footerWidgetDataM.containsMouse) ? Theme.primary : Theme.on_surface_variant
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        font.bold: footer.widgetDataMode
        Accessible.role: Accessible.Button
        Accessible.name: "Toggle Widget Data inspector"
        MouseArea {
            id: footerWidgetDataM
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: footer.toggleWidgetDataRequested()
        }
    }
    Text {
        visible: footer.mode !== "dmenu"
        text: "⌃,  Settings"
        color: footerSettingsM.containsMouse ? Theme.primary : Theme.on_surface_variant
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        Accessible.role: Accessible.Button
        Accessible.name: "Open Settings Center"
        MouseArea {
            id: footerSettingsM
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: footer.openSettingsRequested()
        }
    }
}
