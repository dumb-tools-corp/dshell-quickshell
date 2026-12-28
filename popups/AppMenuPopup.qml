import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

// Global app-menu popup (#10): macOS Help-style fuzzy search across the
// focused app's exported DBusMenu (when present) and the standard window
// actions, with grouped sections and full keyboard navigation.
PopupBase {
    id: root

    popupName: "appmenu"

    readonly property int maxPopupWidth: Math.min(364, screen ? Math.max(280, screen.width - Theme.popupGapLeft - Theme.popupGapRight) : 364)
    readonly property int maxPopupHeight: Math.min(512, screen ? Math.max(240, screen.height - Theme.barHeight - 40) : 512)
    implicitWidth: maxPopupWidth
    implicitHeight: maxPopupHeight

    property string query: ""
    property int selectedFlat: 0
    // [{ type: "header", label } | { type: "item", entry, flatIndex }]
    property var displayItems: []

    function fuzzyMatch(q, text) {
        if (!q) return true;
        const needle = String(q).toLowerCase();
        const hay = String(text || "").toLowerCase();
        let qi = 0;
        for (let i = 0; i < hay.length && qi < needle.length; i++) {
            if (hay[i] === needle[qi]) qi++;
        }
        return qi === needle.length;
    }

    function rebuildDisplay() {
        const out = [];
        const entries = AppMenu.flattenedItems || [];
        const searching = root.query.trim().length > 0;
        let flatIndex = 0;
        let lastMenu = "";
        for (let i = 0; i < entries.length; i++) {
            const entry = entries[i];
            if (!entry) continue;
            const label = String(entry.label || "");
            const menuLabel = String(entry.menuLabel || "Menu");
            if (!root.fuzzyMatch(root.query, label) && !root.fuzzyMatch(root.query, menuLabel)) continue;
            if (!searching && menuLabel !== lastMenu) {
                out.push({ type: "header", label: menuLabel });
                lastMenu = menuLabel;
            }
            out.push({ type: "item", entry: entry, flatIndex: flatIndex });
            flatIndex++;
        }
        root.displayItems = out;
        const count = root.selectableCount();
        if (root.selectedFlat >= count) root.selectedFlat = Math.max(0, count - 1);
    }

    function selectableCount() {
        let n = 0;
        const items = root.displayItems || [];
        for (let i = 0; i < items.length; i++) if (items[i] && items[i].type === "item") n++;
        return n;
    }

    function entryAtFlat(flat) {
        const items = root.displayItems || [];
        for (let i = 0; i < items.length; i++) {
            if (items[i] && items[i].type === "item" && items[i].flatIndex === flat) return items[i].entry;
        }
        return null;
    }

    function moveSelection(delta) {
        const count = root.selectableCount();
        if (count === 0) { root.selectedFlat = 0; return; }
        root.selectedFlat = (root.selectedFlat + delta + count) % count;
        root.scrollToSelected();
    }

    function scrollToSelected() {
        Qt.callLater(() => {
            const items = root.displayItems || [];
            let displayIdx = -1;
            for (let i = 0; i < items.length; i++) {
                if (items[i] && items[i].type === "item" && items[i].flatIndex === root.selectedFlat) { displayIdx = i; break; }
            }
            if (displayIdx < 0) return;
            const delegate = repeater.itemAt(displayIdx);
            if (!delegate) return;
            const pt = delegate.mapToItem(col, 0, 0);
            const top = pt.y;
            const bottom = top + delegate.height;
            if (top < flick.contentY) flick.contentY = Math.max(0, top);
            else if (bottom > flick.contentY + flick.height) flick.contentY = Math.min(Math.max(0, flick.contentHeight - flick.height), bottom - flick.height);
        });
    }

    function activateSelected() {
        const entry = root.entryAtFlat(root.selectedFlat);
        if (!entry) return;
        AppMenu.activateItem(entry);
        root.dismiss();
    }

    onQueryChanged: { root.selectedFlat = 0; root.rebuildDisplay(); }

    onOpenChanged: {
        if (open) {
            root.query = "";
            root.selectedFlat = 0;
            searchField.text = "";
            AppMenu.refresh();
            root.rebuildDisplay();
            Qt.callLater(() => { if (root.open) searchField.forceInputFocus(); });
        }
    }

    Component.onCompleted: {
        root.rebuildDisplay();
        if (open) Qt.callLater(() => { if (root.open) searchField.forceInputFocus(); });
    }

    Connections {
        target: AppMenu
        function onMenusChanged() { root.rebuildDisplay(); }
        function onFlattenedItemsChanged() { root.rebuildDisplay(); }
    }

    Shortcut {
        sequence: "Up"
        enabled: root.open && root.visible
        onActivated: root.moveSelection(-1)
    }
    Shortcut {
        sequence: "Down"
        enabled: root.open && root.visible
        onActivated: root.moveSelection(1)
    }
    Shortcut {
        sequence: "Return"
        enabled: root.open && root.visible
        onActivated: root.activateSelected()
    }
    Shortcut {
        sequence: "Enter"
        enabled: root.open && root.visible
        onActivated: root.activateSelected()
    }

    mask: Region {
        item: surfaceCard
    }

    PopupSurface {
        id: surfaceCard
        animProgress: root.animProgress
        contentHeight: col.implicitHeight
        contentPadding: 14
        maxSurfaceHeight: root.maxPopupHeight
        animateHeight: root.open && root._animShown
        clip: true

        Flickable {
            id: flick
            anchors.fill: parent
            anchors.margins: 14
            contentWidth: width
            contentHeight: col.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height

            ColumnLayout {
                id: col
                width: flick.width
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: AppMenu.activeAppLabel.length > 0 ? AppMenu.activeAppLabel : "App Menu"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize
                        font.bold: true
                        color: Theme.foreground
                        elide: Text.ElideRight
                        Layout.maximumWidth: 150
                    }
                    Text {
                        Layout.fillWidth: true
                        text: AppMenu.activeWindowTitle
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.on_surface_variant
                        elide: Text.ElideRight
                    }
                }

                M3TextField {
                    id: searchField
                    Layout.fillWidth: true
                    variant: "filled"
                    leadingIcon: "search"
                    placeholder: "Search menu actions…"
                    onEdited: (v) => { root.query = v; }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Theme.outline_variant
                }

                Repeater {
                    id: repeater
                    model: root.displayItems

                    delegate: Item {
                        id: row
                        required property var modelData
                        required property int index
                        readonly property bool isHeader: modelData && modelData.type === "header"
                        readonly property bool isItem: modelData && modelData.type === "item"
                        readonly property var entry: isItem ? modelData.entry : null
                        readonly property int flatIndex: isItem ? Number(modelData.flatIndex) : -1
                        readonly property bool isSelected: isItem && flatIndex === root.selectedFlat

                        Layout.fillWidth: true
                        implicitHeight: isHeader ? 22 : 30

                        Text {
                            visible: row.isHeader
                            anchors.left: parent.left
                            anchors.leftMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            text: row.modelData ? String(row.modelData.label || "").toUpperCase() : ""
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            font.bold: true
                            font.letterSpacing: 1.0
                            color: Theme.on_surface_variant
                        }

                        Rectangle {
                            visible: row.isItem
                            anchors.fill: parent
                            radius: 0
                            color: (row.isSelected || rowMouse.containsMouse)
                                   ? Theme.alpha(Theme.primary, 0.16) : "transparent"
                            border.width: row.isSelected ? 1 : 0
                            border.color: Theme.primary
                            Accessible.role: Accessible.MenuItem
                            Accessible.name: row.entry ? String(row.entry.label || "") : ""

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 8

                                Text {
                                    Layout.fillWidth: true
                                    text: row.entry ? String(row.entry.label || "") : ""
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    color: Theme.foreground
                                    elide: Text.ElideRight
                                }
                                Text {
                                    visible: row.entry && String(row.entry.shortcut || "").length > 0
                                    text: row.entry ? String(row.entry.shortcut || "") : ""
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(10)
                                    color: Theme.on_surface_variant
                                }
                                Text {
                                    visible: row.entry && String(row.entry.kind || "") === "dbus"
                                    text: "DBus"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(9)
                                    font.bold: true
                                    color: Theme.on_surface_variant
                                }
                            }

                            MouseArea {
                                id: rowMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: if (row.isItem) root.selectedFlat = row.flatIndex
                                onClicked: {
                                    if (!row.entry) return;
                                    root.selectedFlat = row.flatIndex;
                                    AppMenu.activateItem(row.entry);
                                    root.dismiss();
                                }
                            }
                        }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    visible: root.displayItems.length === 0 && !AppMenu.loading
                    text: AppMenu.lastError.length > 0 ? AppMenu.lastError
                        : (root.query.length > 0 ? "No matching menu actions" : "No app focused")
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.on_surface_variant
                    horizontalAlignment: Text.AlignHCenter
                    topPadding: 12
                    bottomPadding: 12
                }

                Text {
                    Layout.fillWidth: true
                    visible: AppMenu.loading
                    text: "Loading menu…"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.on_surface_variant
                    horizontalAlignment: Text.AlignHCenter
                    topPadding: 12
                    bottomPadding: 12
                }
            }
        }
    }
}
