import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import ".."
import "../services"

// macOS Mission Control / Exposé-inspired Window Overview overlay.
// Shows live window cards across workspaces with click-to-focus, close, minimize, and search.
Scope {
    id: root

    property bool open: false
    property string query: ""

    function doOpen() {
        if (ShellState.screenLocked) return;
        Hyprland.refreshToplevels();
        root.query = "";
        root.open = true;
    }

    function doClose() {
        root.open = false;
        root.query = "";
    }

    function doToggle() {
        if (root.open) doClose();
        else doOpen();
    }

    function normAddr(a) {
        return String(a || "").trim().replace(/^0x/i, "").toLowerCase();
    }

    function findWaylandToplevel(addr) {
        const key = normAddr(addr);
        if (!key || !Hyprland.toplevels || !Hyprland.toplevels.values) return null;
        const vals = Hyprland.toplevels.values;
        for (let i = 0; i < vals.length; i++) {
            const tl = vals[i];
            if (tl && normAddr(tl.address) === key) return tl.wayland;
        }
        return null;
    }

    readonly property var filteredClients: {
        const all = Array.isArray(ShellState.hyprClients) ? ShellState.hyprClients : [];
        const q = root.query.trim().toLowerCase();
        const out = [];
        for (let i = 0; i < all.length; i++) {
            const c = all[i];
            if (!c || c.minimized) continue;
            const hay = (String(c.title || "") + " " + String(c.className || "") + " ws" + String(c.wsId || "")).toLowerCase();
            if (q.length === 0 || hay.indexOf(q) >= 0) out.push(c);
        }
        return out;
    }

    LazyLoader {
        active: root.open

        PanelWindow {
            id: ovWin
            screen: ShellState.focusedScreen || (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
            anchors { top: true; bottom: true; left: true; right: true }
            color: Theme.alpha(Theme.background, 0.78)
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-overview"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            MouseArea {
                anchors.fill: parent
                onClicked: root.doClose()
            }

            FocusScope {
                anchors.fill: parent
                focus: true
                Component.onCompleted: Qt.callLater(() => ovSearchBar.forceInputFocus())

                Keys.onEscapePressed: (ev) => { ev.accepted = true; root.doClose(); }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 32
                    spacing: 20

                    // Top bar: Title + Filter + Workspace pills
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 14

                        Text {
                            text: "Mission Control"
                            color: Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeLarge + 2
                            font.bold: true
                        }

                        // M3 Expressive Workspace quick-jump connected group
                        M3ConnectedButtonGroup {
                            buttonHeight: 30
                            horizontalPadding: 12
                            showCheckIcon: false
                            currentValue: Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : 1
                            options: [
                                { value: 1, label: "1" },
                                { value: 2, label: "2" },
                                { value: 3, label: "3" },
                                { value: 4, label: "4" },
                                { value: 5, label: "5" }
                            ]
                            onSelected: (wsNum) => {
                                Hyprland.dispatch("hl.dsp.focus({ workspace = " + Number(wsNum) + " })");
                                root.doClose();
                            }
                        }

                        Item { Layout.fillWidth: true }

                        M3SearchBar {
                            id: ovSearchBar
                            Layout.fillWidth: false
                            Layout.preferredWidth: 260
                            barHeight: 36
                            placeholder: "Filter windows…"
                            onEdited: (txt) => root.query = txt
                            onAccepted: {
                                if (root.filteredClients.length > 0) {
                                    const c = root.filteredClients[0];
                                    Hyprland.dispatch("hl.dsp.focus({ window = 'address:" + c.address + "' })");
                                    root.doClose();
                                }
                            }
                            onKeyPressed: (ev) => {
                                if (ev.key === Qt.Key_Escape) { ev.accepted = true; root.doClose(); }
                            }
                        }
                    }

                    // Window Grid
                    GridView {
                        id: winGrid
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        cellWidth: Math.max(260, Math.floor(width / Math.max(2, Math.min(4, Math.floor(width / 300)))))
                        cellHeight: Math.round(cellWidth * 0.66)
                        model: root.filteredClients

                        delegate: Item {
                            id: cell
                            required property var modelData
                            width: winGrid.cellWidth
                            height: winGrid.cellHeight

                            Rectangle {
                                id: card
                                anchors.fill: parent
                                anchors.margins: 10
                                radius: Theme.cardRadius
                                color: Theme.surface
                                border.width: cardM.containsMouse ? 2 : 1
                                border.color: cardM.containsMouse ? Theme.primary : Theme.outline_variant
                                clip: true

                                ColumnLayout {
                                    anchors.fill: parent
                                    spacing: 0

                                    // Mini Omarchy-style card header
                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 28
                                        color: Theme.surfaceContainerLow

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10; anchors.rightMargin: 6
                                            spacing: 6

                                            Rectangle {
                                                width: 18; height: 18
                                                radius: Theme.controlRadius
                                                color: Theme.primaryContainer
                                                Text {
                                                    anchors.centerIn: parent
                                                    text: String(cell.modelData.wsId || "")
                                                    color: Theme.primary
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.sf(9)
                                                    font.bold: true
                                                }
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                text: String(cell.modelData.title || cell.modelData.className || "Window")
                                                elide: Text.ElideRight
                                                color: Theme.foreground
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.sf(10)
                                                font.bold: true
                                            }

                                            Rectangle {
                                                width: 20; height: 20
                                                radius: Theme.controlRadius
                                                color: clsM.containsMouse ? Theme.alpha(Theme.error, 0.25) : "transparent"
                                                M3Icon {
                                                    anchors.centerIn: parent
                                                    icon: "close"
                                                    size: Theme.sf(12)
                                                    color: clsM.containsMouse ? Theme.error : Theme.on_surface_variant
                                                }
                                                MouseArea {
                                                    id: clsM
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: Hyprland.dispatch("hl.dsp.window.close({ window = 'address:" + cell.modelData.address + "' })")
                                                }
                                            }
                                        }
                                    }

                                    // Live ScreencopyView preview
                                    Item {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        clip: true

                                        ScreencopyView {
                                            anchors.fill: parent
                                            anchors.margins: 4
                                            captureSource: root.findWaylandToplevel(cell.modelData.address)
                                            live: true
                                            paintCursor: false
                                        }
                                    }
                                }

                                MouseArea {
                                    id: cardM
                                    anchors.fill: parent
                                    anchors.topMargin: 28
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: (m) => {
                                        if (m.button === Qt.MiddleButton) {
                                            Hyprland.dispatch("hl.dsp.window.close({ window = 'address:" + cell.modelData.address + "' })");
                                            return;
                                        }
                                        Hyprland.dispatch("hl.dsp.focus({ window = 'address:" + cell.modelData.address + "' })");
                                        root.doClose();
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
