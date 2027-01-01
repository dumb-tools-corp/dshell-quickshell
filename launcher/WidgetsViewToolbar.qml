import QtQuick
import QtQuick.Layouts
import ".."

// Base UI category filter chip strip for WidgetsView.
RowLayout {
    id: bar

    property string activeCategory: "All"
    property int activeWidgetCount: 0
    property bool installing: false

    signal categorySelected(string category)
    signal installRequested()
    signal scanRequested()

    Layout.fillWidth: true
    spacing: Theme.spaceMNudge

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
        Layout.preferredHeight: 32
        contentWidth: catStrip.implicitWidth
        contentHeight: height
        clip: true

        Row {
            id: catStrip
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.spaceSNudge

            Repeater {
                model: WidgetRegistry.categories
                delegate: BaseChip {
                    required property string modelData
                    variant: "filter"
                    chipHeight: 28
                    selected: bar.activeCategory === modelData
                    label: bar.categoryLabel(modelData)
                    onClicked: bar.categorySelected(modelData)
                }
            }
        }
    }
}
