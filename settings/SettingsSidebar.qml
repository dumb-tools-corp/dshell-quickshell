import QtQuick
import QtQuick.Layouts
import "SettingsCatalog.js" as Cat
import ".."

// Material 3 Expressive Navigation Drawer sidebar for Settings:
// - Compact inline M3SearchBar + App Menu button (no CSD headerbar or drag region)
// - Grouped category navigation using M3NavItem (pill active indicator + filled active icons)
Rectangle {
    id: sidebar

    property string activeCat: "layout"
    property string searchQuery: ""
    property bool searchOpen: false
    property bool menuOpen: false
    property var overrideCountFn: null
    readonly property alias hasSearchFocus: searchBar.inputFocus

    signal categorySelected(string catId)
    signal searchToggled()
    signal searchQueryEdited(string text)
    signal menuToggled()

    function focusSearch() {
        searchBar.forceInputFocus();
        searchBar.selectAll();
    }

    function clearSearchInput() {
        searchBar.text = "";
    }

    color: Theme.surfaceContainerLow

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // ---- INLINE SEARCH + MENU CONTROLS ----
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 50

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 8
                spacing: 6

                M3SearchBar {
                    id: searchBar
                    Layout.fillWidth: true
                    barHeight: 34
                    placeholder: "Search settings…"
                    onEdited: (txt) => sidebar.searchQueryEdited(txt)
                }

                M3IconButton {
                    icon: "more_vert"
                    variant: "standard"
                    checkable: true
                    checked: sidebar.menuOpen
                    accessibleName: "Open settings menu"
                    onClicked: sidebar.menuToggled()
                }
            }
        }

        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.outline_variant }

        // ---- MATERIAL 3 EXPRESSIVE NAVIGATION DRAWER LIST ----
        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            topMargin: 8
            bottomMargin: 12
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: Cat.CATEGORIES

            delegate: Column {
                id: catWrap
                required property var modelData
                required property int index
                readonly property bool showGroupHeader: modelData.group.length > 0
                    && (index === 0 || Cat.CATEGORIES[index - 1].group !== modelData.group)
                width: ListView.view.width

                Item {
                    visible: catWrap.showGroupHeader
                    width: parent.width
                    height: catWrap.index === 0 ? 22 : 30

                    Rectangle {
                        visible: catWrap.index > 0
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        anchors.top: parent.top
                        anchors.topMargin: 6
                        height: 1
                        color: Theme.alpha(Theme.outline_variant, 0.7)
                    }

                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 16
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 4
                        text: catWrap.modelData.group
                        color: Theme.outline
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(9)
                        font.bold: true
                        font.letterSpacing: 1.0
                    }
                }

                Item {
                    width: parent.width
                    height: 40

                    M3NavItem {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        anchors.topMargin: 1
                        anchors.bottomMargin: 1
                        icon: catWrap.modelData.glyph
                        label: catWrap.modelData.label
                        selected: sidebar.activeCat === catWrap.modelData.id && sidebar.searchQuery.trim().length === 0
                        onClicked: sidebar.categorySelected(catWrap.modelData.id)
                    }
                }
            }
        }
    }
}
