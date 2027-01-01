import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import ".."

// Categorized, searchable Hyprland keybind cheatsheet backed by `Keybinds` singleton.
// IPC: quickshell ipc call keybinds toggle | open | close
Scope {
    id: root

    property bool open: false
    property bool windowLoaded: false
    property string query: ""
    property string activeCategory: "All"

    function doToggle() { root.open = !root.open; }
    function doOpen() { root.open = true; }
    function close() {
        root.open = false;
    }

    function cycleCategory(delta) {
        const cats = Keybinds.categories || [];
        if (cats.length === 0) return;
        const idx = Math.max(0, cats.indexOf(root.activeCategory));
        root.activeCategory = cats[(idx + delta + cats.length) % cats.length];
    }

    Timer {
        id: closeAnimTimer
        interval: 170
        repeat: false
        onTriggered: {
            if (!root.open) root.windowLoaded = false;
        }
    }

    onOpenChanged: {
        if (root.open) {
            closeAnimTimer.stop();
            root.windowLoaded = true;
        } else if (root.windowLoaded) {
            closeAnimTimer.restart();
        }
    }

    readonly property var targetScreen: ShellState.focusedScreen

    readonly property var filtered: {
        const q = query.trim().toLowerCase();
        const cat = activeCategory;
        const src = Keybinds.binds || [];
        const out = [];
        for (let i = 0; i < src.length; i++) {
            const b = src[i];
            if (cat !== "All" && b.category !== cat) continue;
            if (q.length > 0 && (b.combo + " " + b.desc + " " + b.category).toLowerCase().indexOf(q) < 0) continue;
            out.push(b);
        }
        return out;
    }



    LazyLoader {
        active: root.windowLoaded
        onActiveChanged: if (!active) Qt.callLater(gc)

        PanelWindow {
            id: kbWin
            screen: root.targetScreen
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-keybinds"
            WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            property bool entered: false
            Component.onCompleted: {
                Qt.callLater(() => {
                    kbWin.entered = root.open;
                    if (root.open) searchField.forceInputFocus();
                });
            }

            Connections {
                target: root
                function onOpenChanged() {
                    kbWin.entered = root.open;
                    if (root.open) Qt.callLater(() => searchField.forceInputFocus());
                }
            }

            Shortcut {
                sequence: "Escape"
                enabled: root.open
                onActivated: root.close()
            }

            function scrollGrid(deltaY) {
                const maxY = Math.max(0, kbGrid.contentHeight - kbGrid.height);
                kbGrid.contentY = Math.max(0, Math.min(maxY, kbGrid.contentY + deltaY));
            }

            FocusScope {
                anchors.fill: parent
                focus: true
                Keys.onEscapePressed: (ev) => { root.close(); ev.accepted = true; }

                Rectangle {
                    anchors.fill: parent
                    color: Qt.rgba(0, 0, 0, 0.50)
                    opacity: kbWin.entered ? 1.0 : 0.0
                    Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                    MouseArea { anchors.fill: parent; onClicked: root.close() }
                }

                Rectangle {
                    id: card
                    width: Math.min(820, parent.width - 48)
                    height: Math.min(580, parent.height - 64)
                    anchors.centerIn: parent
                    radius: Theme.popupRadius
                    color: Theme.surface
                    border.width: Theme.popupBorderWidth
                    border.color: Theme.popupBorderColor
                    opacity: kbWin.entered ? 1.0 : 0.0
                    scale: kbWin.entered ? 1.0 : 0.96
                    Behavior on opacity { NumberAnimation { duration: Theme.motionDefaultEffectsDuration; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: Theme.motionDefaultSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionDefaultOvershoot * 0.45 } }

                    MouseArea { anchors.fill: parent }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 16
                        spacing: 12

                        // Header + Search
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            BaseIcon {
                                icon: "keyboard"
                                color: Theme.primary
                                size: Math.round(18 * Config.fontScale)
                            }
                            Text {
                                text: "Keybinds"
                                color: Theme.foreground
                                font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeLarge; font.bold: true
                            }
                            Text {
                                text: root.filtered.length + " shortcuts"
                                color: Theme.on_surface_variant
                                font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                            }

                            Item { Layout.fillWidth: true }

                            BaseSearchBar {
                                id: searchField
                                Layout.fillWidth: false
                                Layout.preferredWidth: Math.min(260, Math.max(150, card.width - 260))
                                barHeight: 34
                                placeholder: "Filter shortcuts…"
                                Component.onCompleted: { if (text !== root.query) text = root.query; }
                                Connections {
                                    target: root
                                    function onQueryChanged() {
                                        if (searchField.text !== root.query) searchField.text = root.query;
                                    }
                                }
                                onEdited: (txt) => { if (root.query !== txt) root.query = txt; }
                                onCleared: root.query = ""
                                onKeyPressed: (ev) => {
                                    if (ev.key === Qt.Key_Escape) {
                                        root.close();
                                        ev.accepted = true;
                                    } else if (ev.key === Qt.Key_Down) {
                                        kbWin.scrollGrid(80);
                                        ev.accepted = true;
                                    } else if (ev.key === Qt.Key_Up) {
                                        kbWin.scrollGrid(-80);
                                        ev.accepted = true;
                                    } else if (ev.key === Qt.Key_PageDown) {
                                        kbWin.scrollGrid(Math.max(120, kbGrid.height - 40));
                                        ev.accepted = true;
                                    } else if (ev.key === Qt.Key_PageUp) {
                                        kbWin.scrollGrid(-Math.max(120, kbGrid.height - 40));
                                        ev.accepted = true;
                                    } else if (ev.key === Qt.Key_Tab && (ev.modifiers & Qt.ControlModifier)) {
                                        root.cycleCategory(1);
                                        ev.accepted = true;
                                    } else if (ev.key === Qt.Key_Backtab && (ev.modifiers & Qt.ControlModifier)) {
                                        root.cycleCategory(-1);
                                        ev.accepted = true;
                                    }
                                }
                            }
                        }

                        // Base UI Category Filter Chips (keyboard + pointer navigable)
                        Flow {
                            Layout.fillWidth: true
                            spacing: 6

                            Repeater {
                                id: catRepeater
                                model: Keybinds.categories
                                delegate: BaseChip {
                                    id: catChip
                                    required property string modelData
                                    required property int index
                                    variant: "filter"
                                    chipHeight: 28
                                    label: modelData
                                    selected: root.activeCategory === modelData
                                    onClicked: root.activeCategory = catChip.modelData
                                    Keys.onLeftPressed: {
                                        const prev = (catChip.index - 1 + catRepeater.count) % catRepeater.count;
                                        const it = catRepeater.itemAt(prev);
                                        if (it) it.forceActiveFocus();
                                    }
                                    Keys.onRightPressed: {
                                        const next = (catChip.index + 1) % catRepeater.count;
                                        const it = catRepeater.itemAt(next);
                                        if (it) it.forceActiveFocus();
                                    }
                                    Keys.onDownPressed: kbWin.scrollGrid(80)
                                    Keys.onUpPressed: kbWin.scrollGrid(-80)
                                }
                            }
                        }

                        BaseDivider {}

                        // Responsive 1-or-2 column shortcut grid
                        GridView {
                            id: kbGrid
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            readonly property int colCount: width < 600 ? 1 : 2
                            cellWidth: Math.max(1, Math.floor(width / colCount))
                            cellHeight: 40
                            model: root.filtered
                            boundsBehavior: Flickable.StopAtBounds

                            delegate: Item {
                                id: cell
                                required property var modelData
                                width: GridView.view.cellWidth
                                height: GridView.view.cellHeight

                                Rectangle {
                                    anchors.fill: parent
                                    anchors.margins: 3
                                    radius: Theme.windowRounding
                                    color: Theme.alpha(Theme.surface_variant, 0.50)
                                    border.width: 1
                                    border.color: cell.modelData.conflict ? Theme.warning : Theme.outline_variant

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 8; anchors.rightMargin: 8
                                        spacing: 8

                                        Row {
                                            spacing: 3
                                            Repeater {
                                                model: cell.modelData.keys
                                                delegate: Rectangle {
                                                    required property string modelData
                                                    width: kTxt.implicitWidth + 10; height: 20
                                                    radius: Theme.windowRounding
                                                    color: Theme.background
                                                    border.width: 1; border.color: Theme.outline
                                                    Text {
                                                        id: kTxt; anchors.centerIn: parent
                                                        text: modelData
                                                        color: Theme.primary
                                                        font.family: Theme.fontFamily; font.pixelSize: Math.max(9, Theme.fontSizeSmall - 2); font.bold: true
                                                    }
                                                }
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: cell.modelData.desc
                                            elide: Text.ElideRight
                                            color: Theme.foreground
                                            font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall
                                        }
                                    }
                                }
                            }
                        }

                        // Footer
                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                Layout.fillWidth: true
                                text: "Esc Close  ·  ↑/↓ Scroll  ·  Tab Categories  ·  Type to filter"
                                color: Theme.outline
                                font.family: Theme.fontFamily; font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1)
                                elide: Text.ElideRight
                            }
                            Row {
                                visible: Keybinds.conflictCount > 0
                                spacing: Theme.spaceXS
                                BaseIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    icon: "triangle-alert"
                                    size: Math.max(10, Theme.fontSizeSmall - 2)
                                    color: Theme.warning
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: Keybinds.conflictCount + " conflicting"
                                    color: Theme.warning
                                    font.family: Theme.fontFamily; font.pixelSize: Math.max(9, Theme.fontSizeSmall - 1); font.bold: true
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
