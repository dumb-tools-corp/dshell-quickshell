import QtQuick
import QtQuick.Layouts
import ".."

// Category filter strip + one-click Install & Scan buttons for WidgetsView.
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

                    Behavior on color { ColorAnimation { duration: 100 } }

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

    // One-click Install External Widget from any folder containing manifest.json
    Rectangle {
        implicitWidth: installRow.implicitWidth + 14
        implicitHeight: 26
        radius: Config.cornerRadius
        color: installM.containsMouse ? Theme.alpha(Theme.primary, 0.22) : Theme.alpha(Theme.primary, 0.12)
        border.width: 1
        border.color: installM.containsMouse ? Theme.primary : Theme.alpha(Theme.primary, 0.45)
        Accessible.role: Accessible.Button
        Accessible.name: "Install external widget from folder"

        Row {
            id: installRow
            anchors.centerIn: parent
            spacing: 5
            Text {
                text: Theme.icon("󰐕")
                color: Theme.primary
                font.family: Theme.iconFontFor("󰐕")
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
            }
            Text {
                text: bar.installing ? "Installing…" : "Install"
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
            }
        }

        MouseArea {
            id: installM
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: bar.installRequested()
        }
    }

    // Scan ~/.local/share/quickshell/widgets for newly dropped or updated packages
    Rectangle {
        implicitWidth: scanRow.implicitWidth + 14
        implicitHeight: 26
        radius: Config.cornerRadius
        color: scanM.containsMouse ? Theme.alpha(Theme.primary, 0.16) : Theme.surface
        border.width: 1
        border.color: scanM.containsMouse ? Theme.primary : Theme.outline_variant
        Accessible.role: Accessible.Button
        Accessible.name: "Scan external widget packages"

        Row {
            id: scanRow
            anchors.centerIn: parent
            spacing: 5
            Text {
                text: Theme.icon("󰑐")
                color: Theme.primary
                font.family: Theme.iconFontFor("󰑐")
                font.pixelSize: Theme.fontSizeSmall
            }
            Text {
                text: WidgetRegistry.busy ? "Scanning…" : "Scan"
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
            }
        }

        MouseArea {
            id: scanM
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: bar.scanRequested()
        }
    }
}
