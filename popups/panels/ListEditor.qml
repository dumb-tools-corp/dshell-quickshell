import QtQuick
import QtQuick.Layouts
import "../.."
import ".."

ColumnLayout {
    id: le

    property string label: ""
    property string hint: ""
    property string placeholder: ""
    property string emptyText: ""
    property var items: []
    property bool shortenHome: false
    property int maxCollapsedItems: 6
    property int filterThreshold: 10
    property bool expanded: false
    property string filterQuery: ""

    readonly property bool editing: addField.inputFocus || filterBar.inputFocus
    readonly property bool canExpand: le.items.length > le.maxCollapsedItems
    readonly property bool showFilter: le.expanded && le.items.length > le.filterThreshold

    readonly property var filteredItems: {
        const list = Array.isArray(le.items) ? le.items : [];
        const q = le.showFilter ? le.filterQuery.trim().toLowerCase() : "";
        if (q.length === 0) return list;
        const out = [];
        for (let i = 0; i < list.length; i++) {
            const raw = String(list[i] || "");
            if (raw.toLowerCase().indexOf(q) >= 0 || le.formatItem(raw).toLowerCase().indexOf(q) >= 0) {
                out.push(list[i]);
            }
        }
        return out;
    }

    readonly property var collapsedItems: {
        const list = Array.isArray(le.items) ? le.items : [];
        return list.length > le.maxCollapsedItems ? list.slice(0, le.maxCollapsedItems) : list;
    }

    signal added(string text)
    signal removed(string text)
    signal editFocusChanged(var editor, bool active)

    onEditingChanged: le.editFocusChanged(le, le.editing)
    onExpandedChanged: if (!expanded) le.filterQuery = ""
    onItemsChanged: {
        if (le.expanded && le.items.length <= le.maxCollapsedItems) {
            le.expanded = false;
        }
    }

    Layout.fillWidth: true
    spacing: 8
    opacity: enabled ? 1.0 : 0.45

    function formatItem(raw) {
        const s = String(raw || "");
        if (!le.shortenHome) return s;
        const home = Config.expandHome("~").replace(/\/+$/, "");
        if (home.length > 0 && s === home) return "~";
        if (home.length > 0 && s.indexOf(home + "/") === 0) return "~" + s.slice(home.length);
        return s;
    }

    function submitInput() {
        const val = addField.text.trim();
        if (val.length === 0) return;
        le.added(val);
        addField.text = "";
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 2

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                Layout.fillWidth: true
                text: le.label
                elide: Text.ElideRight
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.foreground
            }

            Text {
                text: String(le.items.length)
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                font.bold: true
                color: Theme.on_surface_variant
            }
        }

        Text {
            visible: le.hint.length > 0
            Layout.fillWidth: true
            text: le.hint
            wrapMode: Text.WordWrap
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
            color: Theme.on_surface_variant
        }
    }

    // Inline Base UI Search Bar for expanded long lists
    BaseSearchBar {
        id: filterBar
        visible: le.showFilter
        Layout.fillWidth: true
        barHeight: Theme.sf(34)
        enabled: le.enabled
        placeholder: "Filter " + le.items.length + " items…"
        text: le.filterQuery
        onEdited: (txt) => { if (le.filterQuery !== txt) le.filterQuery = txt; }
        onCleared: le.filterQuery = ""
    }

    Text {
        visible: le.items.length === 0 && le.emptyText.length > 0
        Layout.fillWidth: true
        text: le.emptyText
        wrapMode: Text.WordWrap
        font.family: Theme.fontFamily
        font.pixelSize: Theme.sf(10)
        font.italic: true
        color: Theme.outline
    }

    // Shared row delegate matching PINNED APPS list aesthetic
    Component {
        id: listRowComponent

        ColumnLayout {
            id: rowWrap
            required property var modelData
            required property int index
            readonly property string rawStr: String(modelData)

            width: ListView.view ? ListView.view.width : (parent ? parent.width : 0)
            Layout.fillWidth: true
            spacing: 0

            BaseDivider {
                subtle: true
                visible: rowWrap.index > 0
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: rowWrap.index > 0 ? 6 : 0
                Layout.bottomMargin: 6
                spacing: 6

                Text {
                    Layout.fillWidth: true
                    text: le.formatItem(rowWrap.rawStr)
                    elide: le.shortenHome ? Text.ElideMiddle : Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.fg1
                }

                BaseIconButton {
                    icon: "x"
                    variant: "outlined"
                    danger: true
                    buttonSize: 24
                    iconSize: Theme.sf(12)
                    enabled: le.enabled
                    accessibleName: "Remove " + rowWrap.rawStr
                    onClicked: le.removed(rowWrap.rawStr)
                }
            }
        }
    }

    // Compact row list when collapsed (or when total items <= maxCollapsedItems)
    ColumnLayout {
        visible: le.items.length > 0 && !le.expanded
        Layout.fillWidth: true
        spacing: 0

        Repeater {
            model: (!le.expanded && le.items.length > 0) ? le.collapsedItems : []
            delegate: listRowComponent
        }
    }

    // Bounded virtualized ListView when expanded (keeps 100+ item lists smooth and compact)
    Item {
        visible: le.expanded && le.items.length > 0
        Layout.fillWidth: true
        Layout.preferredHeight: le.filteredItems.length > 0
            ? Math.min(240, Math.max(36, expandedList.contentHeight))
            : Theme.sf(28)

        Text {
            visible: le.filteredItems.length === 0
            anchors.verticalCenter: parent.verticalCenter
            text: "No matching items"
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
            font.italic: true
            color: Theme.outline
        }

        ListView {
            id: expandedList
            visible: le.filteredItems.length > 0
            anchors.fill: parent
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: le.expanded ? le.filteredItems : []
            delegate: listRowComponent
        }
    }

    // Expand / collapse Base UI button for lists longer than maxCollapsedItems
    BaseButton {
        visible: le.canExpand
        fillWidth: true
        variant: "outlined"
        size: "xs"
        enabled: le.enabled
        icon: le.expanded ? "chevron-up" : "chevron-down"
        label: le.expanded ? "Show less" : ("Show all " + le.items.length + " items")
        accessibleName: le.expanded ? ("Collapse " + le.label) : ("Show all " + le.label)
        onClicked: le.expanded = !le.expanded
    }

    // Add new item BaseTextField + BaseIconButton row
    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        BaseTextField {
            id: addField
            Layout.fillWidth: true
            fieldHeight: Theme.sf(32)
            variant: "outlined"
            enabled: le.enabled
            placeholder: le.placeholder
            onAccepted: le.submitInput()
        }

        BaseIconButton {
            readonly property bool canAdd: le.enabled && addField.text.trim().length > 0
            icon: "plus"
            variant: canAdd ? "filled" : "tonal"
            buttonSize: Theme.sf(32)
            iconSize: Theme.sf(15)
            enabled: canAdd
            accessibleName: "Add to " + le.label
            onClicked: le.submitInput()
        }
    }
}
