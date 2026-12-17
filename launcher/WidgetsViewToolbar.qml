import QtQuick
import QtQuick.Layouts
import ".."

// Category filter strip for WidgetsView (external package install & scan are handled via `dctl widget`).
RowLayout {
    id: bar

    property string activeCategory: "All"
    property int activeWidgetCount: 0
    property bool installing: false

    signal categorySelected(string category)
    signal installRequested()
    signal scanRequested()

    Layout.fillWidth: true
    spacing: 10

    function categoryLabel(cat) {
        if (cat === "Active") {
            return bar.activeWidgetCount > 0 ? ("Active (" + bar.activeWidgetCount + ")") : "Active";
        }
        if (cat === "External") {
            const n = WidgetRegistry.approvedExternalWidgets.length;
            return n > 0 ? ("External (" + n + ")") : "External";
        }
        return cat;
    }

    Flickable {
        Layout.fillWidth: true
        Layout.preferredHeight: 28
        contentWidth: catStrip.implicitWidth
        contentHeight: height
        clip: true

        Row {
            id: catStrip
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            Repeater {
                model: WidgetRegistry.categories
                delegate: Rectangle {
                    id: cPill
                    required property string modelData
                    readonly property bool sel: bar.activeCategory === modelData

                    width: cLbl.implicitWidth + 16
                    height: 26
                    radius: Config.cornerRadius
                    color: sel
                           ? Theme.alpha(Theme.primary, 0.16)
                           : (cMouse.containsMouse ? Theme.alpha(Theme.foreground, 0.06) : "transparent")

                    Accessible.role: Accessible.PageTab
                    Accessible.name: bar.categoryLabel(cPill.modelData)

                    Text {
                        id: cLbl
                        anchors.centerIn: parent
                        text: bar.categoryLabel(cPill.modelData)
                        color: cPill.sel ? Theme.primary : Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.bold: cPill.sel
                    }

                    MouseArea {
                        id: cMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: bar.categorySelected(cPill.modelData)
                    }
                }
            }
        }
    }
}
