import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import ".."

// Right-click menu for system tray items with a "Never Show in Tray" option
// (hidden apps can be restored from Bar Settings).
PopupBase {
    id: root

    popupName: "traymenu"
    popupGravity: Edges.Bottom
    readonly property int maxPopupHeight: Math.min(476, screen ? Math.max(200, screen.height - Theme.barHeight - 40) : 476)
    implicitWidth: Math.min(252, screen ? Math.max(200, screen.width - Theme.popupGapLeft - Theme.popupGapRight) : 252)
    implicitHeight: maxPopupHeight
    escapeCloses: root.stack.length === 0

    mask: Region {
        item: surfaceCard
    }

    property var stack: []
    property string selectedKey: ""

    readonly property var trayItem: parentBar ? parentBar.trayItem : null
    readonly property string appKey: trayItem ? String(trayItem.id || trayItem.title || "").trim() : ""
    readonly property string appLabel: trayItem ? String(trayItem.title || trayItem.id || "App").trim() : "App"
    readonly property var current: stack.length > 0 ? stack[stack.length - 1]
                                   : (trayItem && trayItem.hasMenu ? trayItem.menu : null)

    function pushSubmenu(entry) {
        if (!entry || !entry.hasChildren) return;
        root.stack = root.stack.concat([entry]);
        root.selectedKey = "";
        flick.contentY = 0;
    }

    function popSubmenu() {
        if (root.stack.length === 0) return;
        root.stack = root.stack.slice(0, -1);
        root.selectedKey = "";
        flick.contentY = 0;
    }

    function collectNavTargets() {
        const out = [];
        if (root.stack.length > 0) out.push({ key: "back", kind: "back", item: backRow });
        for (let i = 0; i < menuRepeater.count; i++) {
            const it = menuRepeater.itemAt(i);
            if (it && it.e && !it.e.isSeparator && it.e.enabled) {
                out.push({ key: "entry:" + i, kind: "entry", entry: it.e, item: it });
            }
        }
        if (root.stack.length === 0 && root.appKey.length > 0) {
            out.push({ key: "hide", kind: "hide", item: hideRow });
        }
        return out;
    }

    function ensureVisible(item) {
        if (!item) return;
        const pt = item.mapToItem(list, 0, 0);
        const top = pt.y;
        const bottom = top + item.height;
        const maxY = Math.max(0, flick.contentHeight - flick.height);
        if (top < flick.contentY) {
            flick.contentY = Math.max(0, top);
        } else if (bottom > flick.contentY + flick.height) {
            flick.contentY = Math.min(maxY, bottom - flick.height);
        }
    }

    function moveSelection(delta) {
        const targets = collectNavTargets();
        if (targets.length === 0) {
            root.selectedKey = "";
            return;
        }
        let curIdx = -1;
        for (let i = 0; i < targets.length; i++) {
            if (targets[i].key === root.selectedKey) { curIdx = i; break; }
        }
        const nextIdx = curIdx < 0
            ? (delta >= 0 ? 0 : targets.length - 1)
            : (curIdx + delta + targets.length) % targets.length;
        root.selectedKey = targets[nextIdx].key;
        ensureVisible(targets[nextIdx].item);
    }

    function activateSelected(onlyOpenSubmenu) {
        const targets = collectNavTargets();
        let target = null;
        for (let i = 0; i < targets.length; i++) {
            if (targets[i].key === root.selectedKey) { target = targets[i]; break; }
        }
        if (!target) return;
        if (onlyOpenSubmenu) {
            if (target.kind === "entry" && target.entry && target.entry.hasChildren) {
                root.pushSubmenu(target.entry);
            }
            return;
        }
        if (target.kind === "back") {
            root.popSubmenu();
        } else if (target.kind === "entry" && target.entry) {
            if (target.entry.hasChildren) {
                root.pushSubmenu(target.entry);
            } else {
                target.entry.triggered();
                root.dismiss();
            }
        } else if (target.kind === "hide") {
            Config.hideTrayApp(root.appKey);
            Notify.status("Hidden " + root.appLabel + " from system tray");
            root.dismiss();
        }
    }

    onTrayItemChanged: {
        if (stack.length > 0) stack = [];
        selectedKey = "";
    }
    onOpenChanged: {
        if (open) {
            selectedKey = "";
            Qt.callLater(() => { if (root.open) menuKeyScope.forceActiveFocus(); });
        } else if (stack.length > 0) {
            stack = [];
            selectedKey = "";
        }
    }
    Component.onCompleted: {
        if (open) Qt.callLater(() => { if (root.open) menuKeyScope.forceActiveFocus(); });
    }

    Shortcut {
        sequence: "Escape"
        enabled: root.open && root.visible && root.stack.length > 0
        onActivated: root.popSubmenu()
    }

    QsMenuOpener {
        id: opener
        menu: root.current
    }

    PopupSurface {
        id: surfaceCard
        animProgress: root.animProgress
        contentHeight: list.implicitHeight
        contentPadding: 8
        maxSurfaceHeight: root.maxPopupHeight
        animateHeight: root.open && root._animShown
        clip: true

        FocusScope {
            id: menuKeyScope
            anchors.fill: parent
            focus: true

            Keys.onUpPressed: (ev) => { ev.accepted = true; root.moveSelection(-1); }
            Keys.onDownPressed: (ev) => { ev.accepted = true; root.moveSelection(1); }
            Keys.onReturnPressed: (ev) => { ev.accepted = true; root.activateSelected(false); }
            Keys.onEnterPressed: (ev) => { ev.accepted = true; root.activateSelected(false); }
            Keys.onSpacePressed: (ev) => { ev.accepted = true; root.activateSelected(false); }
            Keys.onRightPressed: (ev) => { ev.accepted = true; root.activateSelected(true); }
            Keys.onLeftPressed: (ev) => {
                ev.accepted = true;
                if (root.stack.length > 0) root.popSubmenu();
            }
            Keys.onPressed: (ev) => {
                if (ev.key === Qt.Key_Backspace && root.stack.length > 0) {
                    ev.accepted = true;
                    root.popSubmenu();
                }
            }

            Flickable {
                id: flick
                anchors.fill: parent
                anchors.margins: 8
                clip: true
                contentWidth: width
                contentHeight: list.implicitHeight
                boundsBehavior: Flickable.StopAtBounds

                ColumnLayout {
                    id: list
                    width: flick.width
                    spacing: 2

                    // Back row when inside a submenu
                    Rectangle {
                        id: backRow
                        readonly property bool highlighted: root.selectedKey === "back" || backMouse.containsMouse
                        visible: root.stack.length > 0
                        Layout.fillWidth: true
                        implicitHeight: 30
                        radius: Config.cornerRadius
                        color: highlighted ? Theme.alpha(Theme.foreground, 0.12) : "transparent"
                        border.width: root.selectedKey === "back" ? 1 : 0
                        border.color: Theme.primary
                        Accessible.role: Accessible.MenuItem
                        Accessible.name: "Back to previous menu"

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.leftMargin: 10
                            text: "‹  Back"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize
                            color: Theme.on_surface_variant
                        }
                        MouseArea {
                            id: backMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: root.selectedKey = "back"
                            onClicked: root.popSubmenu()
                        }
                    }

                    Repeater {
                        id: menuRepeater
                        model: root.current ? opener.children : []

                        delegate: Item {
                            id: row
                            required property var modelData
                            required property int index
                            readonly property var e: modelData
                            readonly property bool isKeySelected: root.selectedKey === ("entry:" + index)

                            Layout.fillWidth: true
                            implicitHeight: (e && e.isSeparator) ? 9 : 30

                            Rectangle {
                                visible: !!(row.e && row.e.isSeparator)
                                anchors.centerIn: parent
                                width: parent.width - 8
                                height: 1
                                color: Theme.outline_variant
                            }

                            Rectangle {
                                visible: !!(row.e && !row.e.isSeparator)
                                anchors.fill: parent
                                radius: Config.cornerRadius
                                color: ((rowMouse.containsMouse || row.isKeySelected) && row.e && row.e.enabled)
                                       ? Theme.alpha(Theme.foreground, 0.12) : "transparent"
                                border.width: (row.isKeySelected && row.e && row.e.enabled) ? 1 : 0
                                border.color: Theme.primary
                                Accessible.role: Accessible.MenuItem
                                Accessible.name: String((row.e && row.e.text) || "")

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 8
                                    spacing: 8

                                    Text {
                                        visible: !!(row.e && row.e.buttonType !== QsMenuButtonType.None)
                                        Layout.preferredWidth: 14
                                        horizontalAlignment: Text.AlignHCenter
                                        text: !row.e ? ""
                                              : (row.e.buttonType === QsMenuButtonType.RadioButton
                                                ? (row.e.checkState === Qt.Checked ? "●" : "○")
                                                : (row.e.checkState === Qt.Checked ? "✓" : "☐"))
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSmall
                                        color: (row.e && row.e.checkState === Qt.Checked) ? Theme.primary : Theme.outline
                                    }
                                    IconImage {
                                        visible: !!(row.e && row.e.icon !== "")
                                        implicitSize: 16
                                        source: row.e ? row.e.icon : ""
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: row.e ? String(row.e.text || "") : ""
                                        elide: Text.ElideRight
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSize
                                        color: (row.e && row.e.enabled) ? Theme.foreground : Theme.outline
                                    }
                                    Text {
                                        visible: !!(row.e && row.e.hasChildren)
                                        text: "›"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSize
                                        color: Theme.on_surface_variant
                                    }
                                }

                                MouseArea {
                                    id: rowMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: (row.e && row.e.enabled) ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    enabled: !!(row.e && !row.e.isSeparator && row.e.enabled)
                                    onEntered: root.selectedKey = "entry:" + row.index
                                    onClicked: {
                                        if (!row.e) return;
                                        if (row.e.hasChildren) {
                                            root.pushSubmenu(row.e);
                                        } else {
                                            row.e.triggered();
                                            root.dismiss();
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Divider before tray visibility action
                    Rectangle {
                        visible: root.stack.length === 0 && root.current !== null && root.appKey.length > 0
                        Layout.fillWidth: true
                        Layout.topMargin: 4
                        Layout.bottomMargin: 4
                        height: 1
                        color: Theme.outline_variant
                    }

                    // Hide App from Tray permanently (restorable in Bar Settings)
                    Rectangle {
                        id: hideRow
                        readonly property bool isKeySelected: root.selectedKey === "hide"
                        visible: root.stack.length === 0 && root.appKey.length > 0
                        Layout.fillWidth: true
                        implicitHeight: 30
                        radius: Config.cornerRadius
                        color: (hideMouse.containsMouse || isKeySelected) ? Theme.alpha(Theme.error, 0.18) : "transparent"
                        border.width: isKeySelected ? 1 : 0
                        border.color: Theme.error
                        Accessible.role: Accessible.MenuItem
                        Accessible.name: "Never show " + root.appLabel + " in tray"

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 8

                            Text {
                                text: Theme.icon("󰈉")
                                font.family: Theme.iconFontFor("󰈉")
                                font.pixelSize: Theme.fontSize
                                color: Theme.error
                            }
                            Text {
                                Layout.fillWidth: true
                                text: "Never Show in Tray"
                                elide: Text.ElideRight
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                color: (hideMouse.containsMouse || hideRow.isKeySelected) ? Theme.error : Theme.on_surface_variant
                            }
                        }

                        MouseArea {
                            id: hideMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: root.selectedKey = "hide"
                            onClicked: {
                                Config.hideTrayApp(root.appKey);
                                Notify.status("Hidden " + root.appLabel + " from system tray");
                                root.dismiss();
                            }
                        }
                    }
                }
            }
        }
    }
}
