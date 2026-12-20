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

    readonly property bool editing: addIn.activeFocus || filterIn.activeFocus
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
        const val = addIn.text.trim();
        if (val.length === 0) return;
        le.added(val);
        addIn.text = "";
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

    // Inline filter input for expanded long lists
    Rectangle {
        visible: le.showFilter
        Layout.fillWidth: true
        implicitHeight: Theme.sf(28)
        radius: Config.cornerRadius
        color: Theme.surface
        border.width: 1
        border.color: filterIn.activeFocus ? Theme.primary : Theme.outline_variant

        Behavior on border.color { ColorAnimation { duration: 100 } }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 8
            anchors.rightMargin: 6
            spacing: 6

            M3Icon {
                icon: "search"
                size: Theme.sf(13)
                color: Theme.on_surface_variant
            }

            TextInput {
                id: filterIn
                Layout.fillWidth: true
                Layout.fillHeight: true
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                enabled: le.enabled
                text: le.filterQuery
                onTextChanged: if (le.filterQuery !== text) le.filterQuery = text
                selectByMouse: true
                selectionColor: Theme.primary
                selectedTextColor: Theme.on_primary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.foreground
                Accessible.role: Accessible.EditableText
                Accessible.name: "Filter " + le.label

                Keys.onEscapePressed: (ev) => {
                    ev.accepted = true;
                    le.filterQuery = "";
                    filterIn.focus = false;
                }

                Text {
                    visible: filterIn.text.length === 0
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.right: parent.right
                    elide: Text.ElideRight
                    text: "Filter " + le.items.length + " items…"
                    font: filterIn.font
                    color: Theme.outline
                }
            }

            Rectangle {
                visible: le.filterQuery.length > 0
                implicitWidth: 18
                implicitHeight: 18
                radius: Theme.radiusPill
                color: clrFilterM.containsMouse ? Theme.surfaceContainerHighest : "transparent"

                M3Icon {
                    anchors.centerIn: parent
                    icon: "close"
                    size: Theme.sf(11)
                    color: Theme.on_surface_variant
                }

                MouseArea {
                    id: clrFilterM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: le.filterQuery = ""
                }
            }
        }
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

            Divider {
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
                    color: Theme.foreground
                }

                Rectangle {
                    implicitWidth: 24
                    implicitHeight: 24
                    radius: Theme.radiusPill
                    color: (rmM.containsMouse && le.enabled) ? Theme.error : Theme.surface
                    border.width: 1
                    border.color: (rmM.containsMouse && le.enabled) ? Theme.error : Theme.outline_variant

                    Behavior on color { ColorAnimation { duration: 100 } }
                    Behavior on border.color { ColorAnimation { duration: 100 } }

                    M3Icon {
                        anchors.centerIn: parent
                        icon: "close"
                        size: Theme.sf(12)
                        color: (rmM.containsMouse && le.enabled) ? Theme.on_error : Theme.foreground
                    }

                    MouseArea {
                        id: rmM
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: le.enabled
                        cursorShape: le.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        Accessible.role: Accessible.Button
                        Accessible.name: "Remove " + rowWrap.rawStr
                        onClicked: le.removed(rowWrap.rawStr)
                    }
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

    // Expand / collapse toggle for lists longer than maxCollapsedItems
    Rectangle {
        visible: le.canExpand
        Layout.fillWidth: true
        implicitHeight: Theme.sf(26)
        radius: Theme.radiusPill
        color: (expM.containsMouse && le.enabled) ? Theme.surfaceContainerHighest : Theme.surface
        border.width: 1
        border.color: Theme.outline_variant

        Behavior on color { ColorAnimation { duration: 100 } }

        Row {
            anchors.centerIn: parent
            spacing: 4

            M3Icon {
                anchors.verticalCenter: parent.verticalCenter
                icon: le.expanded ? "expand_less" : "expand_more"
                size: Theme.sf(13)
                color: Theme.on_surface_variant
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: le.expanded
                    ? "Show less"
                    : ("Show all " + le.items.length + " items")
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                font.bold: true
                color: Theme.on_surface_variant
            }
        }

        MouseArea {
            id: expM
            anchors.fill: parent
            hoverEnabled: true
            enabled: le.enabled
            cursorShape: le.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            Accessible.role: Accessible.Button
            Accessible.name: le.expanded ? ("Collapse " + le.label) : ("Show all " + le.label)
            onClicked: le.expanded = !le.expanded
        }
    }

    // Add new item input row
    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: Theme.sf(30)
            radius: Config.cornerRadius
            color: Theme.surface
            border.width: 1
            border.color: addIn.activeFocus ? Theme.primary : Theme.outline_variant

            Behavior on border.color { ColorAnimation { duration: 100 } }

            TextInput {
                id: addIn
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                enabled: le.enabled
                selectByMouse: true
                selectionColor: Theme.primary
                selectedTextColor: Theme.on_primary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.foreground
                Accessible.role: Accessible.EditableText
                Accessible.name: "Add to " + le.label

                onAccepted: le.submitInput()
                Keys.onEscapePressed: (ev) => {
                    ev.accepted = true;
                    addIn.text = "";
                    addIn.focus = false;
                }

                Text {
                    visible: addIn.text.length === 0
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.right: parent.right
                    elide: Text.ElideRight
                    text: le.placeholder
                    font: addIn.font
                    color: Theme.outline
                }
            }
        }

        Rectangle {
            readonly property bool canAdd: le.enabled && addIn.text.trim().length > 0
            implicitWidth: Theme.sf(30)
            implicitHeight: Theme.sf(30)
            radius: Config.cornerRadius
            color: canAdd
                ? (addBtnM.containsMouse ? Qt.lighter(Theme.primary, 1.08) : Theme.primary)
                : (addBtnM.containsMouse ? Theme.surface_variant : Theme.surface)
            border.width: 1
            border.color: canAdd ? Theme.primary : Theme.outline_variant
            Accessible.role: Accessible.Button
            Accessible.name: "Add to " + le.label

            Text {
                anchors.centerIn: parent
                text: Theme.icon("󰐕")
                font.family: Theme.iconFontFor("󰐕")
                font.pixelSize: Math.max(11, Math.round(14 * Config.fontScale))
                color: parent.canAdd ? Theme.on_primary : Theme.on_surface_variant
            }

            MouseArea {
                id: addBtnM
                anchors.fill: parent
                hoverEnabled: true
                enabled: parent.canAdd
                cursorShape: parent.canAdd ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: le.submitInput()
            }
        }
    }
}
