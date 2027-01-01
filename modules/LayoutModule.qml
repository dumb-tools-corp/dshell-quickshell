import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import ".."

// Standalone Hyprland Layout Mode bar module (toggleable via Config.showLayout).
// Cycles Dwindle -> Master -> Scrolling -> Floating (`lua:floating`).
// Left-click / scroll = switch layout; Right-click = open layout picker popover.
Rectangle {
    id: root

    property var parentBar: null
    property color fgColor: Theme.foreground
    property color mutedColor: Theme.color15
    property color hoverColor: Theme.subtleBgHover
    property bool useScrim: false
    property color scrimColor: "transparent"
    property color scrimBorder: "transparent"

    readonly property var hyprLayouts: [
        { id: "dwindle",     label: "Dwindle",   glyph: "layout-grid",    desc: "Automatic dynamic split tiling" },
        { id: "master",      label: "Master",    glyph: "layout-dashboard",     desc: "Master area with stacked windows" },
        { id: "scrolling",   label: "Scrolling", glyph: "gallery-horizontal", desc: "Horizontal scrolling columns" },
        { id: "lua:floating", label: "Floating", glyph: "app-window",        desc: "Free-floating & snapped windows" }
    ]

    function normalizeLayout(layoutId) {
        const clean = String(layoutId || "dwindle").trim().toLowerCase().replace(/[^a-z0-9_:-]/g, "");
        if (clean === "dwindle") return "dwindle";
        if (clean === "master") return "master";
        if (clean === "scrolling") return "scrolling";
        if (clean === "floating" || clean === "lua:floating") return "lua:floating";
        return "dwindle";
    }

    property string currentLayout: normalizeLayout(ShellState.activeLayout || "dwindle")
    property bool menuOpen: false
    property bool _menuClosing: false
    property bool _menuShown: false
    property int menuSelectedIndex: 0

    Timer {
        id: menuCloseTimer
        interval: 140
        repeat: false
        onTriggered: root._menuClosing = false
    }

    onMenuOpenChanged: {
        if (menuOpen) {
            menuCloseTimer.stop();
            root._menuClosing = false;
            let idx = 0;
            for (let i = 0; i < root.hyprLayouts.length; i++) {
                if (root.hyprLayouts[i].id === root.currentLayout) { idx = i; break; }
            }
            root.menuSelectedIndex = idx;
            Qt.callLater(() => { if (root.menuOpen) root._menuShown = true; });
        } else {
            root._menuShown = false;
            root._menuClosing = true;
            menuCloseTimer.restart();
        }
        if (!root.parentBar) return;
        if (menuOpen) {
            if (root.parentBar.activePopup !== "layout") root.parentBar.activePopup = "layout";
        } else {
            if (root.parentBar.activePopup === "layout") root.parentBar.activePopup = "";
        }
    }

    Connections {
        target: root.parentBar
        ignoreUnknownSignals: true
        function onActivePopupChanged() {
            if (root.menuOpen && root.parentBar && root.parentBar.activePopup !== "layout") {
                root.menuOpen = false;
            }
        }
    }

    readonly property var currentLayoutMeta: {
        const k = root.normalizeLayout(root.currentLayout || "dwindle");
        for (let i = 0; i < hyprLayouts.length; i++) {
            if (hyprLayouts[i].id === k) return hyprLayouts[i];
        }
        return hyprLayouts[0];
    }

    readonly property bool barHoverTarget: true
    readonly property bool isHovered: parentBar ? (parentBar.hoveredItem === root) : layMouse.containsMouse
    property double _lastWheelMs: 0

    visible: Config.showLayout
    width: visible ? (layRow.implicitWidth + 14) : 0
    height: Theme.barHeight
    radius: Theme.moduleRadius
    color: (isHovered || menuOpen) ? root.hoverColor : "transparent"

    function applyLayout(layoutId) {
        const target = root.normalizeLayout(layoutId);
        if (!target) return;
        root.menuOpen = false;
        root.currentLayout = target;
        ShellState.activeLayout = target;
        const lua = "local ws = hl.get_active_workspace(); if ws and ws.addressable_name then if hypr_floating_layout then hypr_floating_layout.set_workspace_layout(ws, '" + target + "') else hl.workspace_rule({ workspace = ws.addressable_name, layout = '" + target + "' }) end end";
        Quickshell.execDetached(["sh", "-c", "hyprctl eval \"$1\" >/dev/null 2>&1 && quickshell ipc call osd layout \"$2\" >/dev/null 2>&1", "_", lua, target]);
    }

    function cycleLayout(step) {
        const list = root.hyprLayouts;
        const cur = root.normalizeLayout(root.currentLayout || "dwindle");
        let idx = 0;
        for (let i = 0; i < list.length; i++) {
            if (list[i].id === cur) { idx = i; break; }
        }
        const nextIdx = (idx + step + list.length) % list.length;
        root.applyLayout(list[nextIdx].id);
    }

    function refreshActiveLayout() {
        if (!activeWsProc.running) activeWsProc.running = true;
    }

    Connections {
        target: ShellState
        function onActiveLayoutChanged() {
            const norm = root.normalizeLayout(ShellState.activeLayout);
            if (norm && norm !== root.currentLayout) {
                root.currentLayout = norm;
            }
        }
    }

    Timer {
        id: refreshDebounce
        interval: 90
        repeat: false
        onTriggered: root.refreshActiveLayout()
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (root.parentBar && ShellState.focusedScreen && root.parentBar.screen !== ShellState.focusedScreen) return;
            const name = event ? String(event.name || "") : "";
            if (name === "workspace" || name === "workspacev2" || name === "focusedmon" || name === "configreloaded") {
                refreshDebounce.restart();
            }
        }
    }

    Process {
        id: activeWsProc
        command: ["hyprctl", "activeworkspace", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = String(text || "").trim();
                if (!raw) return;
                try {
                    const obj = JSON.parse(raw);
                    const rawLay = String(obj.tiledLayout || "").trim().toLowerCase();
                    if (rawLay.length > 0) {
                        const lay = root.normalizeLayout(rawLay);
                        root.currentLayout = lay;
                        if (ShellState.activeLayout !== lay) ShellState.activeLayout = lay;
                    }
                } catch (e) {}
            }
        }
    }

    Component.onCompleted: {
        if (!root.parentBar || !ShellState.focusedScreen || root.parentBar.screen === ShellState.focusedScreen) {
            refreshActiveLayout();
        }
    }

    Rectangle {
        visible: root.useScrim && !root.isHovered && !root.menuOpen
        anchors.centerIn: parent
        width: parent.width - 2
        height: Math.max(18, Theme.barHeight - 4)
        radius: Theme.moduleRadius
        color: root.scrimColor
        border.width: 1
        border.color: root.scrimBorder
        Behavior on color { ColorAnimation { duration: Theme.durationFaster } }
    }

    Row {
        id: layRow
        anchors.centerIn: parent
        spacing: 4

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: Theme.barIcon(root.currentLayoutMeta.glyph)
            color: root.currentLayout === "scrolling" ? root.mutedColor : Theme.primary
            opacity: root.currentLayout === "scrolling" ? 0.85 : 1.0
            font.family: Theme.barIconFont
            font.pixelSize: Theme.fontSizeSmall + 1
            style: Text.Normal
            Behavior on color { ColorAnimation { duration: Theme.durationFaster } }
        }
    }

    MouseArea {
        id: layMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: (mouse) => {
            if (mouse.button === Qt.RightButton) {
                root.menuOpen = !root.menuOpen;
            } else {
                if (root.parentBar) root.parentBar.activePopup = "";
                root.cycleLayout(1);
            }
        }
        onWheel: (wheel) => {
            const dy = wheel.angleDelta.y;
            if (dy === 0) return;
            const now = Date.now();
            if (now - root._lastWheelMs < 140) return;
            root._lastWheelMs = now;
            if (dy > 0) root.cycleLayout(-1);
            else root.cycleLayout(1);
        }
    }

    // Layout Picker Popover (right-click -> choose any Hyprland layout directly)
    LazyLoader {
        active: root.menuOpen || root._menuClosing

        PanelWindow {
            id: layoutMenuWin
            screen: root.parentBar ? root.parentBar.screen : null
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-layout-menu"
            WlrLayershell.keyboardFocus: root.menuOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            mask: Region { item: root.menuOpen ? layoutMenuScope : null }

            property real menuAnim: root._menuShown ? 1.0 : 0.0
            Behavior on menuAnim {
                NumberAnimation {
                    duration: Theme.durationFaster
                    easing.type: root._menuShown ? Theme.easingDecelerate : Theme.easingAccelerate
                }
            }

            Shortcut {
                sequence: "Escape"
                enabled: root.menuOpen && layoutMenuWin.visible
                onActivated: root.menuOpen = false
            }

            HyprlandFocusGrab {
                windows: root.parentBar ? [layoutMenuWin, root.parentBar] : [layoutMenuWin]
                active: root.menuOpen && layoutMenuWin.visible
                onCleared: root.menuOpen = false
            }

            FocusScope {
                id: layoutMenuScope
                anchors.fill: parent
                focus: true
                Component.onCompleted: Qt.callLater(() => forceActiveFocus())
                Keys.onEscapePressed: (ev) => { ev.accepted = true; root.menuOpen = false; }
                Keys.onUpPressed: (ev) => {
                    ev.accepted = true;
                    const len = root.hyprLayouts.length;
                    if (len > 0) root.menuSelectedIndex = (root.menuSelectedIndex - 1 + len) % len;
                }
                Keys.onDownPressed: (ev) => {
                    ev.accepted = true;
                    const len = root.hyprLayouts.length;
                    if (len > 0) root.menuSelectedIndex = (root.menuSelectedIndex + 1) % len;
                }
                Keys.onReturnPressed: (ev) => {
                    ev.accepted = true;
                    const opt = root.hyprLayouts[root.menuSelectedIndex];
                    if (opt) root.applyLayout(opt.id);
                }
                Keys.onEnterPressed: (ev) => {
                    ev.accepted = true;
                    const opt = root.hyprLayouts[root.menuSelectedIndex];
                    if (opt) root.applyLayout(opt.id);
                }
                Keys.onSpacePressed: (ev) => {
                    ev.accepted = true;
                    const opt = root.hyprLayouts[root.menuSelectedIndex];
                    if (opt) root.applyLayout(opt.id);
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.menuOpen = false
                }

                Rectangle {
                    id: layoutMenuCard
                    readonly property bool bottomAnchored: !!(root.parentBar && root.parentBar.isBottomBar)
                    width: 214
                    height: layMenuCol.implicitHeight + 16
                    x: {
                        const p = (root.parentBar && root.parentBar.contentItem)
                            ? root.mapToItem(root.parentBar.contentItem, 0, 0)
                            : root.mapToItem(null, 0, 0);
                        const base = root.parentBar ? root.parentBar.margins.left : Theme.barMargin;
                        const maxX = Math.max(Theme.popupGapLeft, layoutMenuWin.width - width - Theme.popupGapRight);
                        return Math.round(Math.max(Theme.popupGapLeft, Math.min(maxX, base + p.x)));
                    }
                    y: {
                        const barH = root.parentBar ? root.parentBar.height : Theme.barHeight;
                        const barM = root.parentBar ? root.parentBar.margins.top : Theme.barMargin;
                        const slide = Math.round((1.0 - layoutMenuWin.menuAnim) * -6);
                        return barM + barH + Theme.popupGapTop + slide;
                    }
                    opacity: layoutMenuWin.menuAnim
                    scale: 0.96 + 0.04 * layoutMenuWin.menuAnim
                    transformOrigin: bottomAnchored ? Item.Bottom : Item.Top
                    radius: Theme.popupRadius
                    color: Theme.alpha(Theme.surface, 0.97)
                    border.width: Theme.popupBorderWidth
                    border.color: Theme.popupBorderColor

                    MouseArea { anchors.fill: parent }

                    ColumnLayout {
                        id: layMenuCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 8
                        spacing: 3

                        Text {
                            Layout.leftMargin: 6
                            Layout.bottomMargin: 2
                            text: "WORKSPACE LAYOUT"
                            color: Theme.on_surface_variant
                            font.family: Theme.monoFontFamily
                            font.pixelSize: Math.max(9, Math.round(9 * Config.fontScale))
                            font.bold: true
                            font.letterSpacing: 0.7
                        }

                        Repeater {
                            model: root.hyprLayouts
                            delegate: Rectangle {
                                id: layOpt
                                required property var modelData
                                required property int index
                                readonly property bool active: root.currentLayout === modelData.id
                                readonly property bool selected: root.menuSelectedIndex === index
                                Layout.fillWidth: true
                                Layout.preferredHeight: 34
                                radius: Theme.moduleRadius
                                Accessible.role: Accessible.MenuItem
                                Accessible.name: layOpt.modelData.label + ", " + layOpt.modelData.desc
                                color: active ? Theme.alpha(Theme.primary, 0.22)
                                              : ((layOptM.containsMouse || selected) ? Theme.surface_variant : "transparent")
                                border.width: (active || selected) ? 1 : 0
                                border.color: selected ? Theme.primary : Theme.alpha(Theme.primary, 0.65)

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 8
                                    spacing: 8

                                    Text {
                                        text: Theme.barIcon(layOpt.modelData.glyph)
                                        color: (layOpt.active || layOpt.selected) ? Theme.primary : Theme.on_surface_variant
                                        font.family: Theme.barIconFont
                                        font.pixelSize: Theme.iconPx(layOpt.modelData.glyph, Math.max(11, Math.round(14 * Config.fontScale)))
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 0
                                        Text {
                                            text: layOpt.modelData.label
                                            color: (layOpt.active || layOpt.selected) ? Theme.foreground : Theme.on_surface
                                            font.family: Theme.monoFontFamily
                                            font.pixelSize: Theme.fontSizeSmall
                                            font.bold: layOpt.active
                                        }
                                        Text {
                                            text: layOpt.modelData.desc
                                            color: Theme.outline
                                            font.family: Theme.monoFontFamily
                                            font.pixelSize: Math.max(9, Math.round(9 * Config.fontScale))
                                        }
                                    }

                                    Text {
                                        visible: layOpt.active
                                        text: Theme.barIcon("check")
                                        color: Theme.primary
                                        font.family: Theme.barIconFont
                                        font.pixelSize: Theme.iconPx("check", Theme.fontSize)
                                    }
                                }

                                MouseArea {
                                    id: layOptM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: root.menuSelectedIndex = layOpt.index
                                    onClicked: root.applyLayout(layOpt.modelData.id)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
