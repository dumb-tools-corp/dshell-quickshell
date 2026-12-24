import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Dock settings: dock appearance, layout, behaviour, window filtering,
// indicators, and pinned app/file management on one scrollable page.
ColumnLayout {
    id: pg

    required property var panel

    visible: pg.panel.page === "dock" || pg.panel.singlePage
    Layout.fillWidth: true
    spacing: 12

    readonly property bool advanced: !!pg.panel.advancedVisible
    readonly property string position: {
        const p = String(Config.dockPosition || "bottom").toLowerCase();
        return (p === "left" || p === "right") ? p : "bottom";
    }
    readonly property bool verticalDock: pg.position !== "bottom"
    readonly property bool dynamicOpacityLocked: Config.dockTransparent && Config.dockDynamicOpacity
    readonly property real displayedDockOpacity: dynamicOpacityLocked
        ? Number(ShellState.dockDynamicOpacity)
        : Number(Config.dockOpacity)
    readonly property var pinnedApps: Array.isArray(Config.dockPinnedApps) ? Config.dockPinnedApps : []
    readonly property var pinnedFiles: Array.isArray(Config.dockPinnedFiles) ? Config.dockPinnedFiles : []

    // Pinned app drag state
    property int pinDragIndex: -1
    property int pinDragTarget: -1
    property bool pinDragging: false

    function resolveAppLabel(appId) {
        const raw = String(appId || "").trim();
        if (!raw) return "";
        if (typeof DesktopEntries !== "undefined") {
            const entry = DesktopEntries.heuristicLookup(raw);
            if (entry && entry.name) return String(entry.name);
        }
        return raw;
    }

    function updatePinDrag(sceneY) {
        const rows = [];
        for (let i = 0; i < pinnedListCol.children.length; i++) {
            const ch = pinnedListCol.children[i];
            if (ch && ch.pinIndex !== undefined) rows.push(ch);
        }
        rows.sort((a, b) => a.pinIndex - b.pinIndex);
        const pt = pinnedListCol.mapFromItem(null, 0, sceneY);
        let target = rows.length;
        for (let j = 0; j < rows.length; j++) {
            const r = rows[j];
            if (pt.y < r.y + r.height * 0.5) {
                target = r.pinIndex;
                break;
            }
        }
        pg.pinDragTarget = target;
    }

    function commitPinDrag(fromIdx, insertIdx) {
        const cur = pg.pinnedApps.slice();
        if (fromIdx < 0 || fromIdx >= cur.length) return;
        let to = Math.max(0, Math.min(cur.length, insertIdx));
        if (fromIdx < to) to -= 1;
        if (to === fromIdx) return;
        const moved = cur.splice(fromIdx, 1)[0];
        cur.splice(to, 0, moved);
        HyprSettings.setConfig("dockPinnedApps", cur, "Reorder pinned dock apps");
    }

    function removePinnedApp(idx) {
        const cur = pg.pinnedApps.slice();
        if (idx < 0 || idx >= cur.length) return;
        cur.splice(idx, 1);
        HyprSettings.setConfig("dockPinnedApps", cur, "Unpin dock app");
    }

    function clearPinnedFiles() {
        HyprSettings.setConfig("dockPinnedFiles", [], "Clear pinned dock files");
    }

    // =========================================================================
    // DOCK
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        SectionLabel {
            title: "DOCK"
            detail: pg.advanced ? "Advanced options shown" : ""
        }

        SectionCard {
            SettingRow {
                label: "Show dock"
                hint: "Display the dock on every monitor"
                type: "bool"
                value: Config.showDock
                onChangedTo: (v) => HyprSettings.setConfig("showDock", v, "Show dock")
            }

            Divider { subtle: true }

            SettingRow {
                label: "Dock position"
                hint: "Screen edge for the dock"
                type: "choice"
                enabled: Config.showDock
                value: pg.position
                choices: [
                    { val: "bottom", label: "Bottom" },
                    { val: "left", label: "Left" },
                    { val: "right", label: "Right" }
                ]
                onChangedTo: (v) => {
                    if (Config.showDock) HyprSettings.setConfig("dockPosition", v, "Dock position");
                }
            }

            Divider { subtle: true }

            SettingRow {
                label: "Icon size"
                hint: "Base size of dock icons"
                type: "int"
                unit: "px"
                min: 28; max: 56; step: 2
                enabled: Config.showDock
                value: Config.dockIconSize
                onChangedTo: (v) => {
                    if (Config.showDock) HyprSettings.setConfig("dockIconSize", v, "Dock icon size");
                }
                onEditFocusChanged: (ed, a) => pg.panel.setEditing(ed, a)
            }

            Divider { subtle: true }

            SettingRow {
                label: "Auto-hide dock"
                hint: pg.verticalDock
                    ? ("Always hide until the pointer reaches the " + pg.position + " edge")
                    : "Always hide until the pointer reaches the bottom edge"
                type: "bool"
                enabled: Config.showDock
                value: Config.dockAutoHide
                onChangedTo: (v) => {
                    if (Config.showDock) HyprSettings.setConfig("dockAutoHide", v, "Auto-hide dock");
                }
            }

            Divider { subtle: true }

            SettingRow {
                label: "Dodge windows"
                hint: "Automatically hide when a window overlaps the dock"
                type: "bool"
                enabled: Config.showDock && !Config.dockAutoHide
                value: Config.dockDodgeWindows
                onChangedTo: (v) => {
                    if (Config.showDock) HyprSettings.setConfig("dockDodgeWindows", v, "Dock dodge windows");
                }
            }

            // ---- Advanced dock options ----
            Divider { subtle: true; visible: pg.advanced }

            SettingRow {
                visible: pg.advanced
                label: "Item alignment"
                hint: pg.verticalDock
                    ? "Align the vertical dock along the screen edge"
                    : "Align the dock horizontally"
                type: "choice"
                enabled: Config.showDock
                value: Config.dockAlignment
                choices: [
                    { val: "left", label: pg.verticalDock ? "Top" : "Left" },
                    { val: "center", label: "Center" },
                    { val: "right", label: pg.verticalDock ? "Bottom" : "Right" }
                ]
                onChangedTo: (v) => {
                    if (Config.showDock) HyprSettings.setConfig("dockAlignment", v, "Dock item alignment");
                }
            }

            Divider { subtle: true; visible: pg.advanced }

            SettingRow {
                visible: pg.advanced
                label: "Offset dock"
                hint: "Float the dock from the screen edge using your window gap"
                type: "bool"
                enabled: Config.showDock
                value: Config.dockOffset
                onChangedTo: (v) => {
                    if (Config.showDock) HyprSettings.setConfig("dockOffset", v, "Offset dock");
                }
            }

            Divider { subtle: true; visible: pg.advanced }

            SettingRow {
                visible: pg.advanced
                label: "Transparent dock"
                type: "bool"
                enabled: Config.showDock
                value: Config.dockTransparent
                onChangedTo: (next) => {
                    if (!Config.showDock) return;
                    HyprSettings.setConfig("dockTransparent", next, "Transparent dock");
                    if (next && Config.dockOpacity >= 0.7) HyprSettings.setConfig("dockOpacity", 0.0, "Dock opacity");
                    else if (!next && Config.dockOpacity < 0.99) HyprSettings.setConfig("dockOpacity", 1.0, "Dock opacity");
                }
            }

            Divider { subtle: true; visible: pg.advanced }

            SettingRow {
                visible: pg.advanced
                label: "Dynamic dock opacity"
                type: "bool"
                enabled: Config.showDock && Config.dockTransparent
                value: Config.dockTransparent && Config.dockDynamicOpacity
                onChangedTo: (v) => {
                    if (Config.showDock && Config.dockTransparent) HyprSettings.setConfig("dockDynamicOpacity", v, "Dynamic dock opacity");
                }
            }

            Divider { subtle: true; visible: pg.advanced }

            OpacityStepsRow {
                visible: pg.advanced
                label: "Dock opacity"
                enabled: Config.showDock
                displayedOpacity: pg.displayedDockOpacity
                locked: pg.dynamicOpacityLocked
                onSelectedOpacity: (v) => {
                    if (!Config.showDock) return;
                    const wantTrans = v < 0.99;
                    Config.set("dockOpacity", v);
                    if (Config.dockTransparent !== wantTrans) Config.set("dockTransparent", wantTrans);
                }
            }

            Divider { subtle: true; visible: pg.advanced }

            SettingRow {
                visible: pg.advanced
                label: "Hover tooltips"
                hint: "Display application names when hovering dock icons"
                type: "bool"
                enabled: Config.showDock
                value: Config.dockShowTooltips
                onChangedTo: (v) => {
                    if (Config.showDock) HyprSettings.setConfig("dockShowTooltips", v, "Dock hover tooltips");
                }
            }
        }
    }

    // =========================================================================
    // PINNED APPS & FILES
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6
        opacity: Config.showDock ? 1.0 : 0.45

        SectionLabel {
            title: "PINNED APPS"
            detail: pg.pinnedApps.length > 1 ? "Drag to reorder" : String(pg.pinnedApps.length)
        }

        SectionCard {
            Text {
                visible: pg.pinnedApps.length === 0
                Layout.fillWidth: true
                text: "No pinned apps. Right-click any running app in the dock to pin it."
                wrapMode: Text.WordWrap
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                color: Theme.on_surface_variant
            }

            ColumnLayout {
                id: pinnedListCol
                visible: pg.pinnedApps.length > 0
                Layout.fillWidth: true
                spacing: 6

                Repeater {
                    model: pg.pinnedApps
                    delegate: ColumnLayout {
                        id: pinWrap
                        required property string modelData
                        required property int index
                        readonly property int pinIndex: index
                        Layout.fillWidth: true
                        spacing: 4

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 2
                            radius: 1
                            color: Theme.primary
                            visible: pg.pinDragging && pg.pinDragTarget === pinWrap.index
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            opacity: (pg.pinDragging && pg.pinDragIndex === pinWrap.index) ? 0.45 : 1.0

                            Item {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 28

                                RowLayout {
                                    anchors.fill: parent
                                    spacing: 5

                                    M3Icon {
                                        Layout.preferredWidth: 16
                                        Layout.alignment: Qt.AlignVCenter
                                        icon: "drag_indicator"
                                        size: Theme.sf(12)
                                        color: pinMouse.containsMouse ? Theme.primary : Theme.outline
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        Layout.alignment: Qt.AlignVCenter
                                        text: pg.resolveAppLabel(pinWrap.modelData)
                                        elide: Text.ElideRight
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSmall
                                        color: Theme.foreground
                                    }
                                }

                                MouseArea {
                                    id: pinMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: Config.showDock
                                    preventStealing: true
                                    cursorShape: pg.pinDragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                                    property real pressY: 0
                                    property bool moved: false

                                    onPressed: (mouse) => {
                                        if (mouse.button !== Qt.LeftButton) return;
                                        pressY = pinMouse.mapToItem(null, mouse.x, mouse.y).y;
                                        moved = false;
                                    }
                                    onPositionChanged: (mouse) => {
                                        if (!(mouse.buttons & Qt.LeftButton)) return;
                                        const sy = pinMouse.mapToItem(null, mouse.x, mouse.y).y;
                                        if (!moved && Math.abs(sy - pressY) > 5) {
                                            moved = true;
                                            pg.pinDragging = true;
                                            pg.pinDragIndex = pinWrap.index;
                                            pg.pinDragTarget = pinWrap.index;
                                        }
                                        if (moved) pg.updatePinDrag(sy);
                                    }
                                    onReleased: {
                                        if (moved) {
                                            const from = pg.pinDragIndex;
                                            const target = pg.pinDragTarget;
                                            pg.pinDragging = false;
                                            pg.pinDragIndex = -1;
                                            pg.pinDragTarget = -1;
                                            pg.commitPinDrag(from, target);
                                        }
                                    }
                                    onCanceled: {
                                        moved = false;
                                        pg.pinDragging = false;
                                        pg.pinDragIndex = -1;
                                        pg.pinDragTarget = -1;
                                    }
                                }
                            }

                            Rectangle {
                                implicitWidth: 24
                                implicitHeight: 24
                                radius: Theme.radiusPill
                                color: (rmM.containsMouse && Config.showDock) ? Theme.error : Theme.surface
                                border.width: 1
                                border.color: (rmM.containsMouse && Config.showDock) ? Theme.error : Theme.outline_variant

                                M3Icon {
                                    anchors.centerIn: parent
                                    icon: "close"
                                    size: Theme.sf(12)
                                    color: (rmM.containsMouse && Config.showDock) ? Theme.on_error : Theme.foreground
                                }

                                MouseArea {
                                    id: rmM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: Config.showDock
                                    cursorShape: Config.showDock ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: pg.removePinnedApp(pinWrap.index)
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 2
                            radius: 1
                            color: Theme.primary
                            visible: pg.pinDragging
                                && pinWrap.index === pg.pinnedApps.length - 1
                                && pg.pinDragTarget === pg.pinnedApps.length
                        }
                    }
                }
            }

            Divider { subtle: true; visible: pg.advanced && pg.pinnedFiles.length > 0 }

            RowLayout {
                visible: pg.advanced && pg.pinnedFiles.length > 0
                Layout.fillWidth: true
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: pg.pinnedFiles.length + " pinned file" + (pg.pinnedFiles.length === 1 ? "" : "s")
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                    color: Theme.on_surface_variant
                }

                Rectangle {
                    implicitWidth: clearLbl.implicitWidth + 16
                    implicitHeight: 24
                    radius: Theme.radiusPill
                    color: (clrM.containsMouse && Config.showDock) ? Theme.primary : Theme.surface
                    border.width: 1
                    border.color: (clrM.containsMouse && Config.showDock) ? Theme.primary : Theme.outline_variant

                    Text {
                        id: clearLbl
                        anchors.centerIn: parent
                        text: "Clear files"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        font.bold: true
                        color: (clrM.containsMouse && Config.showDock) ? Theme.on_primary : Theme.foreground
                    }

                    MouseArea {
                        id: clrM
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: Config.showDock
                        cursorShape: Config.showDock ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: pg.clearPinnedFiles()
                    }
                }
            }
        }
    }
}
