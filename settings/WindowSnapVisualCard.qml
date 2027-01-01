import QtQuick
import QtQuick.Layouts
import "../popups"
import ".."

// Unified Windows -> Layout controller:
// 1. Default Layout visual picker (sets Hyprland `general.layout` for "Same as Default" workspaces)
// 2. General Window Behavior (Workspace Count, Borderless Solo, Resize on Border)
// 3. Per-Layout Settings cleanly separated into Dwindle, Master, Scrolling, and Floating tabs
ColumnLayout {
    id: root

    property bool showAdvanced: false
    property string highlightedItemId: ""

    readonly property string normalizedDefaultLayout: {
        const s = String(HyprSettings.layout || "dwindle").trim().toLowerCase();
        if (s === "floating" || s === "lua:floating") return "lua:floating";
        if (s === "master" || s === "scrolling" || s === "dwindle") return s;
        return "dwindle";
    }

    property string activeLayoutTab: normalizedDefaultLayout
    property bool _userPickedTab: false

    onNormalizedDefaultLayoutChanged: {
        if (!_userPickedTab) activeLayoutTab = normalizedDefaultLayout;
    }

    onHighlightedItemIdChanged: {
        const id = String(highlightedItemId || "");
        if (id.indexOf("dwindle_") === 0) { activeLayoutTab = "dwindle"; _userPickedTab = true; }
        else if (id.indexOf("master_") === 0) { activeLayoutTab = "master"; _userPickedTab = true; }
        else if (id.indexOf("scrolling_") === 0) { activeLayoutTab = "scrolling"; _userPickedTab = true; }
        else if (id.indexOf("float_") === 0) { activeLayoutTab = "lua:floating"; _userPickedTab = true; }
    }

    Layout.fillWidth: true
    spacing: 16

    // =========================================================================
    // 1. DEFAULT LAYOUT PICKER (backs "Same as Default" in Per-Workspace Layouts)
    // =========================================================================
    ColumnLayout {
        objectName: "setting-item:default_layout"
        Layout.fillWidth: true
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                Layout.fillWidth: true
                Layout.leftMargin: 4
                text: "Default Layout"
                color: Theme.primary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
            }

            Text {
                text: "Used by workspaces set to Same as Default"
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                elide: Text.ElideRight
            }
        }

        GridLayout {
            Layout.fillWidth: true
            columns: 4
            columnSpacing: 8
            rowSpacing: 8

            // ---- DWINDLE ----
            LayoutPresetCard {
                Layout.fillWidth: true
                title: "Dwindle"
                subtitle: "Dynamic splits"
                selected: root.normalizedDefaultLayout === "dwindle"
                highlighted: root.highlightedItemId === "default_layout"
                onPicked: {
                    HyprSettings.setHypr("general.layout", "dwindle", "Default Layout");
                    root.activeLayoutTab = "dwindle";
                    root._userPickedTab = true;
                }
                preview: Item {
                    anchors.fill: parent
                    anchors.margins: 6
                    Rectangle {
                        x: 0; y: 0
                        width: Math.floor((parent.width - 3) * 0.5)
                        height: parent.height
                        radius: Theme.windowRounding
                        color: root.normalizedDefaultLayout === "dwindle" ? Theme.alpha(Theme.primary, 0.32) : Theme.surfaceContainerHigh
                        border.width: 1
                        border.color: root.normalizedDefaultLayout === "dwindle" ? Theme.primary : Theme.outline_variant
                    }
                    Rectangle {
                        x: Math.floor((parent.width - 3) * 0.5) + 3; y: 0
                        width: parent.width - x
                        height: Math.floor((parent.height - 3) * 0.5)
                        radius: Theme.windowRounding
                        color: Theme.surfaceContainerHigh
                        border.width: 1
                        border.color: root.normalizedDefaultLayout === "dwindle" ? Theme.alpha(Theme.primary, 0.6) : Theme.outline_variant
                    }
                    Rectangle {
                        x: Math.floor((parent.width - 3) * 0.5) + 3
                        y: Math.floor((parent.height - 3) * 0.5) + 3
                        width: parent.width - x
                        height: parent.height - y
                        radius: Theme.windowRounding
                        color: Theme.surfaceContainerHigh
                        border.width: 1
                        border.color: root.normalizedDefaultLayout === "dwindle" ? Theme.alpha(Theme.primary, 0.6) : Theme.outline_variant
                    }
                }
            }

            // ---- MASTER ----
            LayoutPresetCard {
                Layout.fillWidth: true
                title: "Master"
                subtitle: "Main + stack"
                selected: root.normalizedDefaultLayout === "master"
                highlighted: root.highlightedItemId === "default_layout"
                onPicked: {
                    HyprSettings.setHypr("general.layout", "master", "Default Layout");
                    root.activeLayoutTab = "master";
                    root._userPickedTab = true;
                }
                preview: Item {
                    anchors.fill: parent
                    anchors.margins: 6
                    Rectangle {
                        x: 0; y: 0
                        width: Math.floor((parent.width - 3) * 0.60)
                        height: parent.height
                        radius: Theme.windowRounding
                        color: root.normalizedDefaultLayout === "master" ? Theme.alpha(Theme.primary, 0.32) : Theme.surfaceContainerHigh
                        border.width: 1
                        border.color: root.normalizedDefaultLayout === "master" ? Theme.primary : Theme.outline_variant
                    }
                    Column {
                        x: Math.floor((parent.width - 3) * 0.60) + 3
                        width: parent.width - x
                        height: parent.height
                        spacing: 2
                        Repeater {
                            model: 3
                            Rectangle {
                                width: parent.width
                                height: Math.floor((parent.height - 4) / 3)
                                radius: Theme.windowRounding
                                color: Theme.surfaceContainerHigh
                                border.width: 1
                                border.color: root.normalizedDefaultLayout === "master" ? Theme.alpha(Theme.primary, 0.6) : Theme.outline_variant
                            }
                        }
                    }
                }
            }

            // ---- SCROLLING ----
            LayoutPresetCard {
                Layout.fillWidth: true
                title: "Scrolling"
                subtitle: "Column strip"
                selected: root.normalizedDefaultLayout === "scrolling"
                highlighted: root.highlightedItemId === "default_layout"
                onPicked: {
                    HyprSettings.setHypr("general.layout", "scrolling", "Default Layout");
                    root.activeLayoutTab = "scrolling";
                    root._userPickedTab = true;
                }
                preview: Item {
                    anchors.fill: parent
                    anchors.margins: 6
                    clip: true
                    Row {
                        anchors.fill: parent
                        spacing: 3
                        Rectangle {
                            width: Math.floor(parent.width * 0.44)
                            height: parent.height
                            radius: Theme.windowRounding
                            color: root.normalizedDefaultLayout === "scrolling" ? Theme.alpha(Theme.primary, 0.32) : Theme.surfaceContainerHigh
                            border.width: 1
                            border.color: root.normalizedDefaultLayout === "scrolling" ? Theme.primary : Theme.outline_variant
                        }
                        Rectangle {
                            width: Math.floor(parent.width * 0.44)
                            height: parent.height
                            radius: Theme.windowRounding
                            color: Theme.surfaceContainerHigh
                            border.width: 1
                            border.color: root.normalizedDefaultLayout === "scrolling" ? Theme.alpha(Theme.primary, 0.6) : Theme.outline_variant
                        }
                        Rectangle {
                            width: Math.floor(parent.width * 0.35)
                            height: parent.height
                            radius: Theme.windowRounding
                            color: Theme.alpha(Theme.surfaceContainerHigh, 0.6)
                            border.width: 1
                            border.color: Theme.outline_variant
                        }
                    }
                }
            }

            // ---- FLOATING ----
            LayoutPresetCard {
                Layout.fillWidth: true
                title: "Floating"
                subtitle: "Free + splits"
                selected: root.normalizedDefaultLayout === "lua:floating"
                highlighted: root.highlightedItemId === "default_layout"
                onPicked: {
                    HyprSettings.setHypr("general.layout", "lua:floating", "Default Layout");
                    root.activeLayoutTab = "lua:floating";
                    root._userPickedTab = true;
                }
                preview: Item {
                    anchors.fill: parent
                    anchors.margins: 6
                    Rectangle {
                        x: 2; y: 2
                        width: Math.floor(parent.width * 0.62)
                        height: Math.floor(parent.height * 0.72)
                        radius: Theme.windowRounding
                        color: Theme.surfaceContainerHigh
                        border.width: 1
                        border.color: root.normalizedDefaultLayout === "lua:floating" ? Theme.alpha(Theme.primary, 0.6) : Theme.outline_variant
                    }
                    Rectangle {
                        x: Math.floor(parent.width * 0.32)
                        y: Math.floor(parent.height * 0.24)
                        width: Math.floor(parent.width * 0.66)
                        height: Math.floor(parent.height * 0.72)
                        radius: Theme.windowRounding
                        color: root.normalizedDefaultLayout === "lua:floating" ? Theme.alpha(Theme.primary, 0.30) : Theme.surfaceContainerHighest
                        border.width: 1
                        border.color: root.normalizedDefaultLayout === "lua:floating" ? Theme.primary : Theme.outline_variant
                    }
                }
            }
        }
    }

    // =========================================================================
    // 2. GENERAL WINDOW BEHAVIOR (shared across all layouts)
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            Layout.leftMargin: 4
            text: "General Behavior"
            color: Theme.primary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.appListGap

            // Workspace Count
            LayoutPrefRow {
                objectName: "setting-item:workspace_count"
                listPosition: "first"
                title: "Workspace Count"
                desc: "Number of workspaces shown in the bar and layout list (1–10)"
                highlighted: root.highlightedItemId === "workspace_count"

                RowLayout {
                    spacing: 6
                    BaseIconButton {
                        icon: "minus"
                        variant: "tonal"
                        buttonSize: 28
                        iconSize: Theme.sf(13)
                        enabled: Config.workspaceCount > 1
                        accessibleName: "Decrease workspace count"
                        onClicked: HyprSettings.setConfig("workspaceCount", Math.max(1, Config.workspaceCount - 1), "Workspace Count")
                    }
                    Rectangle {
                        Layout.preferredWidth: 34
                        Layout.preferredHeight: 26
                        radius: Theme.appControlRadius
                        color: Theme.surfaceContainerHigh
                        border.width: 1
                        border.color: Theme.outline_variant
                        Text {
                            anchors.centerIn: parent
                            text: String(Config.workspaceCount)
                            color: Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(11)
                            font.bold: true
                        }
                    }
                    BaseIconButton {
                        icon: "plus"
                        variant: "tonal"
                        buttonSize: 28
                        iconSize: Theme.sf(13)
                        enabled: Config.workspaceCount < 10
                        accessibleName: "Increase workspace count"
                        onClicked: HyprSettings.setConfig("workspaceCount", Math.min(10, Config.workspaceCount + 1), "Workspace Count")
                    }
                }
            }

            // Borderless Solo Windows
            LayoutPrefRow {
                objectName: "setting-item:solo_window_no_borders"
                listPosition: "middle"
                title: "Borderless Solo Windows"
                desc: "Remove outer gaps and borders when only one tiled window is open"
                highlighted: root.highlightedItemId === "solo_window_no_borders"

                BaseSwitch {
                    checked: Config.soloWindowNoBorders
                    onToggled: HyprSettings.setConfig("soloWindowNoBorders", !Config.soloWindowNoBorders, "Borderless Solo Windows")
                }
            }

            // Resize on Border
            LayoutPrefRow {
                objectName: "setting-item:resize_on_border"
                listPosition: "last"
                title: "Resize on Border"
                desc: "Drag window borders and split dividers with the pointer to resize"
                highlighted: root.highlightedItemId === "resize_on_border"

                BaseSwitch {
                    checked: HyprSettings.resizeOnBorder
                    onToggled: HyprSettings.setHypr("general.resize_on_border", !HyprSettings.resizeOnBorder, "Resize on Border")
                }
            }
        }
    }

    // =========================================================================
    // 3. PER-LAYOUT SETTINGS (collapsible per-layout sections, no duplicate tab bar)
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            Layout.leftMargin: 4
            text: "Layout Settings"
            color: Theme.primary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
        }

        // ---- 3A. DWINDLE SETTINGS ----
        LayoutSectionHeader {
            icon: "layout-dashboard"
            title: "Dwindle"
            subtitle: "Binary split orientation, smart split, and split ratio"
            expanded: root.activeLayoutTab === "dwindle"
            isDefault: root.normalizedDefaultLayout === "dwindle"
            onToggled: {
                root.activeLayoutTab = (root.activeLayoutTab === "dwindle") ? "" : "dwindle";
                root._userPickedTab = true;
            }
        }

        ColumnLayout {
            visible: root.activeLayoutTab === "dwindle"
            Layout.fillWidth: true
            spacing: Theme.appListGap

            LayoutPrefRow {
                objectName: "setting-item:dwindle_preserve_split"
                listPosition: "first"
                title: "Preserve Split"
                desc: "Keep split orientation fixed when windows open or close"
                highlighted: root.highlightedItemId === "dwindle_preserve_split"

                BaseSwitch {
                    checked: HyprSettings.dwindlePreserveSplit
                    onToggled: HyprSettings.setHypr("dwindle.preserve_split", !HyprSettings.dwindlePreserveSplit, "Dwindle Preserve Split")
                }
            }

            LayoutPrefRow {
                objectName: "setting-item:dwindle_force_split"
                listPosition: "middle"
                title: "New Split Side"
                desc: "Where newly opened windows are placed in the split"
                highlighted: root.highlightedItemId === "dwindle_force_split"

                BaseConnectedButtonGroup {
                    buttonHeight: 28
                    horizontalPadding: 9
                    showCheckIcon: false
                    currentValue: HyprSettings.dwindleForceSplit
                    options: [
                        { id: 0, label: "Cursor" },
                        { id: 1, label: "Left / Top" },
                        { id: 2, label: "Right / Bot" }
                    ]
                    onSelected: (v) => HyprSettings.setHypr("dwindle.force_split", Number(v), "Dwindle Force Split")
                }
            }

            LayoutPrefRow {
                objectName: "setting-item:dwindle_smart_split"
                listPosition: "middle"
                title: "Smart Split"
                desc: "Choose split direction from cursor position inside the active pane"
                highlighted: root.highlightedItemId === "dwindle_smart_split"

                BaseSwitch {
                    checked: HyprSettings.dwindleSmartSplit
                    onToggled: HyprSettings.setHypr("dwindle.smart_split", !HyprSettings.dwindleSmartSplit, "Dwindle Smart Split")
                }
            }

            LayoutPrefRow {
                objectName: "setting-item:dwindle_smart_resizing"
                listPosition: "middle"
                title: "Smart Resizing"
                desc: "Determine resize direction from pointer quadrant on the window"
                highlighted: root.highlightedItemId === "dwindle_smart_resizing"

                BaseSwitch {
                    checked: HyprSettings.dwindleSmartResizing
                    onToggled: HyprSettings.setHypr("dwindle.smart_resizing", !HyprSettings.dwindleSmartResizing, "Dwindle Smart Resizing")
                }
            }

            LayoutPrefRow {
                objectName: "setting-item:dwindle_default_split_ratio"
                listPosition: root.showAdvanced ? "middle" : "last"
                title: "Default Split Ratio"
                desc: "Initial size ratio when splitting a window (1.0 = even 50/50)"
                highlighted: root.highlightedItemId === "dwindle_default_split_ratio"

                LayoutSliderPill {
                    value: HyprSettings.dwindleDefaultSplitRatio
                    minValue: 0.5
                    maxValue: 1.5
                    stepSize: 0.05
                    label: Number(HyprSettings.dwindleDefaultSplitRatio).toFixed(2)
                    accessibleName: "Dwindle default split ratio"
                    onChanged: (v) => HyprSettings.setHypr("dwindle.default_split_ratio", v, "Dwindle Split Ratio")
                }
            }

            LayoutPrefRow {
                visible: root.showAdvanced
                objectName: "setting-item:dwindle_use_active"
                listPosition: "middle"
                title: "Prefer Active Window for Splits"
                desc: "Split the focused window instead of the window under the pointer"
                highlighted: root.highlightedItemId === "dwindle_use_active"

                BaseSwitch {
                    checked: HyprSettings.dwindleUseActiveForSplits
                    onToggled: HyprSettings.setHypr("dwindle.use_active_for_splits", !HyprSettings.dwindleUseActiveForSplits, "Dwindle Active Splits")
                }
            }

            LayoutPrefRow {
                visible: root.showAdvanced
                objectName: "setting-item:dwindle_width_mult"
                listPosition: "middle"
                title: "Auto-Split Width Multiplier"
                desc: "Bias automatic horizontal vs vertical split threshold"
                highlighted: root.highlightedItemId === "dwindle_width_mult"

                LayoutSliderPill {
                    value: HyprSettings.dwindleSplitWidthMultiplier
                    minValue: 0.5
                    maxValue: 2.0
                    stepSize: 0.1
                    label: Number(HyprSettings.dwindleSplitWidthMultiplier).toFixed(1) + "x"
                    accessibleName: "Dwindle split width multiplier"
                    onChanged: (v) => HyprSettings.setHypr("dwindle.split_width_multiplier", v, "Dwindle Width Multiplier")
                }
            }

            LayoutPrefRow {
                visible: root.showAdvanced
                objectName: "setting-item:dwindle_precise_move"
                listPosition: "last"
                title: "Precise Mouse Drop"
                desc: "Drop dragged tiled windows based on exact pointer quadrant"
                highlighted: root.highlightedItemId === "dwindle_precise_move"

                BaseSwitch {
                    checked: HyprSettings.dwindlePreciseMouseMove
                    onToggled: HyprSettings.setHypr("dwindle.precise_mouse_move", !HyprSettings.dwindlePreciseMouseMove, "Dwindle Precise Mouse Move")
                }
            }
        }

        // ---- 3B. MASTER SETTINGS ----
        LayoutSectionHeader {
            icon: "layout-dashboard"
            title: "Master"
            subtitle: "Master placement, size ratio, and stack behavior"
            expanded: root.activeLayoutTab === "master"
            isDefault: root.normalizedDefaultLayout === "master"
            onToggled: {
                root.activeLayoutTab = (root.activeLayoutTab === "master") ? "" : "master";
                root._userPickedTab = true;
            }
        }

        ColumnLayout {
            visible: root.activeLayoutTab === "master"
            Layout.fillWidth: true
            spacing: Theme.appListGap

            LayoutPrefRow {
                objectName: "setting-item:master_orientation"
                listPosition: "first"
                title: "Master Placement"
                desc: "Side of the screen reserved for the master area"
                highlighted: root.highlightedItemId === "master_orientation"

                BaseDropdown {
                    Layout.preferredWidth: Math.round(138 * Config.fontScale)
                    controlHeight: 28
                    currentValue: String(HyprSettings.masterOrientation || "left")
                    options: [
                        { id: "left",   label: "Left" },
                        { id: "right",  label: "Right" },
                        { id: "top",    label: "Top" },
                        { id: "bottom", label: "Bottom" },
                        { id: "center", label: "Center" }
                    ]
                    accessibleName: "Master area orientation"
                    onSelected: (v) => HyprSettings.setHypr("master.orientation", String(v), "Master Placement")
                }
            }

            LayoutPrefRow {
                objectName: "setting-item:master_mfact"
                listPosition: "middle"
                title: "Master Size Ratio"
                desc: "Fraction of screen area allocated to the master window"
                highlighted: root.highlightedItemId === "master_mfact"

                LayoutSliderPill {
                    value: HyprSettings.masterMfact
                    minValue: 0.25
                    maxValue: 0.85
                    stepSize: 0.05
                    label: Math.round(Number(HyprSettings.masterMfact) * 100) + "%"
                    accessibleName: "Master size ratio"
                    onChanged: (v) => HyprSettings.setHypr("master.mfact", v, "Master Ratio")
                }
            }

            LayoutPrefRow {
                objectName: "setting-item:master_new_status"
                listPosition: "middle"
                title: "New Window Role"
                desc: "Whether new windows join the stack, replace master, or inherit focus"
                highlighted: root.highlightedItemId === "master_new_status"

                BaseConnectedButtonGroup {
                    buttonHeight: 28
                    horizontalPadding: 10
                    showCheckIcon: false
                    currentValue: String(HyprSettings.masterNewStatus || "slave")
                    options: [
                        { id: "slave",   label: "Stack" },
                        { id: "master",  label: "Master" },
                        { id: "inherit", label: "Inherit" }
                    ]
                    onSelected: (v) => HyprSettings.setHypr("master.new_status", String(v), "Master New Window Role")
                }
            }

            LayoutPrefRow {
                objectName: "setting-item:master_new_on_top"
                listPosition: "middle"
                title: "New Window on Top"
                desc: "Insert newly opened stack windows at the top instead of bottom"
                highlighted: root.highlightedItemId === "master_new_on_top"

                BaseSwitch {
                    checked: HyprSettings.masterNewOnTop
                    onToggled: HyprSettings.setHypr("master.new_on_top", !HyprSettings.masterNewOnTop, "Master New on Top")
                }
            }

            LayoutPrefRow {
                objectName: "setting-item:master_focus_on_close"
                listPosition: root.showAdvanced ? "middle" : "last"
                title: "Focus Master on Close"
                desc: "Return focus to the master window whenever a window closes"
                highlighted: root.highlightedItemId === "master_focus_on_close"

                BaseSwitch {
                    checked: HyprSettings.masterFocusMasterOnClose
                    onToggled: HyprSettings.setHypr("master.focus_master_on_close", !HyprSettings.masterFocusMasterOnClose, "Focus Master on Close")
                }
            }

            LayoutPrefRow {
                visible: root.showAdvanced
                objectName: "setting-item:master_smart_resizing"
                listPosition: "middle"
                title: "Smart Resizing"
                desc: "Choose resize edge based on cursor position within the window"
                highlighted: root.highlightedItemId === "master_smart_resizing"

                BaseSwitch {
                    checked: HyprSettings.masterSmartResizing
                    onToggled: HyprSettings.setHypr("master.smart_resizing", !HyprSettings.masterSmartResizing, "Master Smart Resizing")
                }
            }

            LayoutPrefRow {
                visible: root.showAdvanced
                objectName: "setting-item:master_keep_pos"
                listPosition: "middle"
                title: "Keep Master Position Alone"
                desc: "Hold master in its configured position even when the stack is empty"
                highlighted: root.highlightedItemId === "master_keep_pos"

                BaseSwitch {
                    checked: HyprSettings.masterAlwaysKeepPosition
                    onToggled: HyprSettings.setHypr("master.always_keep_position", !HyprSettings.masterAlwaysKeepPosition, "Keep Master Position")
                }
            }

            LayoutPrefRow {
                visible: root.showAdvanced
                objectName: "setting-item:master_small_split"
                listPosition: "middle"
                title: "Allow Small Master Split"
                desc: "Split additional master windows horizontally inside the master area"
                highlighted: root.highlightedItemId === "master_small_split"

                BaseSwitch {
                    checked: HyprSettings.masterAllowSmallSplit
                    onToggled: HyprSettings.setHypr("master.allow_small_split", !HyprSettings.masterAllowSmallSplit, "Allow Small Master Split")
                }
            }

            LayoutPrefRow {
                visible: root.showAdvanced
                objectName: "setting-item:master_center_slaves"
                listPosition: "last"
                title: "Center Master Min Stack"
                desc: "Minimum stack windows required before centering master"
                highlighted: root.highlightedItemId === "master_center_slaves"

                LayoutSliderPill {
                    value: HyprSettings.masterSlaveCountForCenter
                    minValue: 1
                    maxValue: 6
                    stepSize: 1
                    isInt: true
                    label: String(HyprSettings.masterSlaveCountForCenter)
                    accessibleName: "Center master minimum stack windows"
                    onChanged: (v) => HyprSettings.setHypr("master.slave_count_for_center_master", Math.round(v), "Center Master Min Stack")
                }
            }
        }

        // ---- 3C. SCROLLING SETTINGS ----
        LayoutSectionHeader {
            icon: "gallery-horizontal"
            title: "Scrolling"
            subtitle: "Column width, scroll direction, focus fit, and wrapping"
            expanded: root.activeLayoutTab === "scrolling"
            isDefault: root.normalizedDefaultLayout === "scrolling"
            onToggled: {
                root.activeLayoutTab = (root.activeLayoutTab === "scrolling") ? "" : "scrolling";
                root._userPickedTab = true;
            }
        }

        ColumnLayout {
            visible: root.activeLayoutTab === "scrolling"
            Layout.fillWidth: true
            spacing: Theme.appListGap

            LayoutPrefRow {
                objectName: "setting-item:scrolling_column_width"
                listPosition: "first"
                title: "Default Column Width"
                desc: "Width fraction assigned to each newly opened column"
                highlighted: root.highlightedItemId === "scrolling_column_width"

                LayoutSliderPill {
                    value: HyprSettings.scrollingColumnWidth
                    minValue: 0.25
                    maxValue: 1.0
                    stepSize: 0.05
                    label: Math.round(Number(HyprSettings.scrollingColumnWidth) * 100) + "%"
                    accessibleName: "Scrolling default column width"
                    onChanged: (v) => HyprSettings.setHypr("scrolling.column_width", v, "Scrolling Column Width")
                }
            }

            LayoutPrefRow {
                objectName: "setting-item:scrolling_direction"
                listPosition: "middle"
                title: "Scroll Direction"
                desc: "Direction in which new columns append and the strip scrolls"
                highlighted: root.highlightedItemId === "scrolling_direction"

                BaseConnectedButtonGroup {
                    buttonHeight: 28
                    horizontalPadding: 10
                    showCheckIcon: false
                    currentValue: String(HyprSettings.scrollingDirection || "right")
                    options: [
                        { id: "right", label: "Right" },
                        { id: "left",  label: "Left" },
                        { id: "down",  label: "Down" },
                        { id: "up",    label: "Up" }
                    ]
                    onSelected: (v) => HyprSettings.setHypr("scrolling.direction", String(v), "Scrolling Direction")
                }
            }

            LayoutPrefRow {
                objectName: "setting-item:scrolling_fullscreen_single"
                listPosition: "middle"
                title: "Expand Single Column"
                desc: "Stretch a lone column to span the full monitor width"
                highlighted: root.highlightedItemId === "scrolling_fullscreen_single"

                BaseSwitch {
                    checked: HyprSettings.scrollingFullscreenOnOneColumn
                    onToggled: HyprSettings.setHypr("scrolling.fullscreen_on_one_column", !HyprSettings.scrollingFullscreenOnOneColumn, "Expand Single Column")
                }
            }

            LayoutPrefRow {
                objectName: "setting-item:scrolling_focus_fit"
                listPosition: "middle"
                title: "Focus Fit Method"
                desc: "How the strip scrolls to bring a focused column into view"
                highlighted: root.highlightedItemId === "scrolling_focus_fit"

                BaseConnectedButtonGroup {
                    buttonHeight: 28
                    horizontalPadding: 12
                    showCheckIcon: false
                    currentValue: HyprSettings.scrollingFocusFitMethod
                    options: [
                        { id: 0, label: "Center" },
                        { id: 1, label: "Fit Edge" }
                    ]
                    onSelected: (v) => HyprSettings.setHypr("scrolling.focus_fit_method", Number(v), "Scrolling Focus Fit")
                }
            }

            LayoutPrefRow {
                objectName: "setting-item:scrolling_follow_focus"
                listPosition: "middle"
                title: "Follow Focus"
                desc: "When focusing a column automatically scrolls the tape"
                highlighted: root.highlightedItemId === "scrolling_follow_focus"

                BaseConnectedButtonGroup {
                    buttonHeight: 28
                    horizontalPadding: 9
                    showCheckIcon: false
                    currentValue: HyprSettings.scrollingFollowFocus
                    options: [
                        { id: 0, label: "Off" },
                        { id: 1, label: "Click + Focus" },
                        { id: 2, label: "Always" }
                    ]
                    onSelected: (v) => HyprSettings.setHypr("scrolling.follow_focus", Number(v), "Scrolling Follow Focus")
                }
            }

            LayoutPrefRow {
                objectName: "setting-item:scrolling_wrap_focus"
                listPosition: root.showAdvanced ? "middle" : "last"
                title: "Wrap Focus"
                desc: "Cycle from the last column back to the first when navigating"
                highlighted: root.highlightedItemId === "scrolling_wrap_focus"

                BaseSwitch {
                    checked: HyprSettings.scrollingWrapFocus
                    onToggled: HyprSettings.setHypr("scrolling.wrap_focus", !HyprSettings.scrollingWrapFocus, "Scrolling Wrap Focus")
                }
            }

            LayoutPrefRow {
                visible: root.showAdvanced
                objectName: "setting-item:scrolling_wrap_swap"
                listPosition: "middle"
                title: "Wrap Column Swap"
                desc: "Allow moving columns past the end of the strip to wrap around"
                highlighted: root.highlightedItemId === "scrolling_wrap_swap"

                BaseSwitch {
                    checked: HyprSettings.scrollingWrapSwapcol
                    onToggled: HyprSettings.setHypr("scrolling.wrap_swapcol", !HyprSettings.scrollingWrapSwapcol, "Scrolling Wrap Swap")
                }
            }

            LayoutPrefRow {
                visible: root.showAdvanced
                objectName: "setting-item:scrolling_min_visible"
                listPosition: "middle"
                title: "Follow Min Visible"
                desc: "Minimum visible window fraction required before focus scrolls"
                highlighted: root.highlightedItemId === "scrolling_min_visible"

                LayoutSliderPill {
                    value: HyprSettings.scrollingFollowMinVisible
                    minValue: 0.1
                    maxValue: 1.0
                    stepSize: 0.05
                    label: Math.round(Number(HyprSettings.scrollingFollowMinVisible) * 100) + "%"
                    accessibleName: "Scrolling minimum visible fraction"
                    onChanged: (v) => HyprSettings.setHypr("scrolling.follow_min_visible", v, "Scrolling Min Visible")
                }
            }

            LayoutPrefRow {
                visible: root.showAdvanced
                objectName: "setting-item:scrolling_explicit_widths"
                listPosition: "last"
                title: "Preset Column Widths"
                desc: "Comma-separated widths cycled by colresize +conf / -conf"
                highlighted: root.highlightedItemId === "scrolling_explicit_widths"

                BaseTextField {
                    Layout.fillWidth: false
                    Layout.preferredWidth: 168
                    fieldHeight: 30
                    variant: "outlined"
                    placeholder: "0.333, 0.5, 0.667, 1.0"
                    text: String(HyprSettings.scrollingExplicitColumnWidths || "")
                    onEditingDone: {
                        const t = text.trim();
                        if (t.length > 0 && t !== String(HyprSettings.scrollingExplicitColumnWidths || "")) {
                            HyprSettings.setHypr("scrolling.explicit_column_widths", t, "Scrolling Preset Widths");
                        }
                    }
                    onAccepted: {
                        const t = text.trim();
                        if (t.length > 0 && t !== String(HyprSettings.scrollingExplicitColumnWidths || "")) {
                            HyprSettings.setHypr("scrolling.explicit_column_widths", t, "Scrolling Preset Widths");
                        }
                    }
                }
            }
        }

        // ---- 3D. FLOATING SETTINGS (Windows 11 floating + Dwindle split behavior) ----
        LayoutSectionHeader {
            icon: "app-window"
            title: "Floating"
            subtitle: "Edge snapping, snap layouts, and split zones"
            expanded: root.activeLayoutTab === "lua:floating"
            isDefault: root.normalizedDefaultLayout === "lua:floating"
            onToggled: {
                root.activeLayoutTab = (root.activeLayoutTab === "lua:floating") ? "" : "lua:floating";
                root._userPickedTab = true;
            }
        }

        ColumnLayout {
            visible: root.activeLayoutTab === "lua:floating"
            Layout.fillWidth: true
            spacing: 10

            // ---- EDGE SNAPPING & SPLITS ----
            VisualToggleTile {
                Layout.fillWidth: true
                objectName: "setting-item:float_snap_enabled"
                title: "Edge Snapping & Splits"
                subtitle: Config.floatSnapEnabled ? "Snap edges & dynamic Dwindle splits" : "Free floating only"
                checked: Config.floatSnapEnabled
                highlighted: root.highlightedItemId === "float_snap_enabled"
                onToggled: HyprSettings.setConfig("floatSnapEnabled", !Config.floatSnapEnabled, "Edge Snapping & Tiling")

                preview: Item {
                    anchors.fill: parent
                    Row {
                        anchors.fill: parent
                        anchors.margins: 6
                        spacing: 4
                        Rectangle {
                            width: (parent.width - 4) * 0.5
                            height: parent.height
                            radius: Theme.windowRounding
                            color: Config.floatSnapEnabled ? Theme.alpha(Theme.primary, 0.25) : Theme.surfaceContainerHigh
                            border.width: 1
                            border.color: Config.floatSnapEnabled ? Theme.primary : Theme.outline_variant
                        }
                        Rectangle {
                            width: (parent.width - 4) * 0.5
                            height: parent.height
                            radius: Theme.windowRounding
                            color: Theme.alpha(Theme.surfaceContainerHighest, 0.65)
                            border.width: 1
                            border.color: Config.floatSnapEnabled ? Theme.alpha(Theme.primary, 0.55) : Theme.outline_variant
                        }
                    }
                }
            }

            // Snap Geometry & Assist card (when Edge Snapping is enabled)
            Rectangle {
                visible: Config.floatSnapEnabled
                Layout.fillWidth: true
                implicitHeight: snapCol.implicitHeight + 28
                radius: Theme.appCardRadius
                color: Theme.surfaceContainer
                border.width: 1
                border.color: Theme.outline_variant

                ColumnLayout {
                    id: snapCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 14
                    spacing: 12

                    GridLayout {
                        objectName: "setting-item:float_snap_side"
                        Layout.fillWidth: true
                        columns: 3
                        columnSpacing: 8

                        SnapSplitTile {
                            Layout.fillWidth: true
                            label: "Halves"
                            ratios: [0.5, 0.5]
                            selected: String(Config.floatSnapSideMode || "halves") === "halves"
                            onPicked: HyprSettings.setConfig("floatSnapSideMode", "halves", "Side Snap Geometry")
                        }
                        SnapSplitTile {
                            Layout.fillWidth: true
                            label: "Thirds"
                            ratios: [0.34, 0.66]
                            selected: String(Config.floatSnapSideMode || "") === "thirds"
                            onPicked: HyprSettings.setConfig("floatSnapSideMode", "thirds", "Side Snap Geometry")
                        }
                        SnapSplitTile {
                            Layout.fillWidth: true
                            label: "Columns"
                            ratios: [0.33, 0.34, 0.33]
                            selected: String(Config.floatSnapSideMode || "") === "columns"
                            onPicked: HyprSettings.setConfig("floatSnapSideMode", "columns", "Side Snap Geometry")
                        }
                    }

                    RowLayout {
                        objectName: "setting-item:float_snap_top_action"
                        Layout.fillWidth: true
                        spacing: 12

                        Text {
                            text: "Top edge drag"
                            color: Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.weight: Font.Medium
                        }

                        Item { Layout.fillWidth: true }

                        BaseConnectedButtonGroup {
                            buttonHeight: 28
                            horizontalPadding: 10
                            showCheckIcon: false
                            currentValue: String(Config.floatSnapTopAction || "layouts")
                            options: [
                                { id: "layouts",  label: "Layouts" },
                                { id: "maximize", label: "Maximize" },
                                { id: "top_half", label: "Top Half" }
                            ]
                            onSelected: (v) => HyprSettings.setConfig("floatSnapTopAction", String(v), "Top Edge Action")
                        }
                    }

                    Flow {
                        Layout.fillWidth: true
                        spacing: 6

                        BaseChip {
                            objectName: "setting-item:float_snap_topbar"
                            variant: "filter"
                            icon: "layout-dashboard"
                            label: "Top Snap Bar"
                            selected: Config.floatSnapTopBar
                            onClicked: HyprSettings.setConfig("floatSnapTopBar", !Config.floatSnapTopBar, "Top-Edge Snap Bar")
                        }

                        BaseChip {
                            objectName: "setting-item:float_snap_assist"
                            variant: "filter"
                            icon: "app-window"
                            label: "Snap Assist"
                            selected: Config.floatSnapAssist
                            onClicked: HyprSettings.setConfig("floatSnapAssist", !Config.floatSnapAssist, "Snap Assist Picker")
                        }

                        BaseChip {
                            objectName: "setting-item:float_snap_unsnap"
                            variant: "filter"
                            icon: "undo"
                            label: "Unsnap on Drag"
                            selected: Config.floatSnapUnsnapOnDrag
                            onClicked: HyprSettings.setConfig("floatSnapUnsnapOnDrag", !Config.floatSnapUnsnapOnDrag, "Unsnap on Drag")
                        }

                        BaseChip {
                            visible: root.showAdvanced || root.highlightedItemId === "float_snap_directional"
                            objectName: "setting-item:float_snap_directional"
                            variant: "filter"
                            icon: "grid-2x2"
                            label: "Corner Quarters"
                            selected: Config.floatSnapDirectional
                            onClicked: HyprSettings.setConfig("floatSnapDirectional", !Config.floatSnapDirectional, "Corner Snap Zones")
                        }
                    }
                }
            }

            // Advanced Snap Tuning sliders (shown inside Floating tab when Advanced is enabled)
            ColumnLayout {
                visible: Config.floatSnapEnabled && root.showAdvanced
                Layout.fillWidth: true
                spacing: Theme.appListGap

                LayoutPrefRow {
                    objectName: "setting-item:float_snap_edge"
                    listPosition: "first"
                    title: "Snap Edge Threshold"
                    desc: "Pointer distance from edge to trigger snap preview"
                    highlighted: root.highlightedItemId === "float_snap_edge"

                    LayoutSliderPill {
                        value: Config.floatSnapEdgeThreshold
                        minValue: 8
                        maxValue: 64
                        stepSize: 4
                        isInt: true
                        label: Math.round(Config.floatSnapEdgeThreshold) + "px"
                        accessibleName: "Snap edge threshold"
                        onChanged: (v) => HyprSettings.setConfig("floatSnapEdgeThreshold", Math.round(v), "Snap Edge Threshold")
                    }
                }

                LayoutPrefRow {
                    objectName: "setting-item:float_snap_gap"
                    listPosition: "middle"
                    title: "Snapped Window Gap"
                    desc: "Fallback gap between snapped floating windows when gaps_in is 0"
                    highlighted: root.highlightedItemId === "float_snap_gap"

                    LayoutSliderPill {
                        value: Config.floatSnapGap
                        minValue: 0
                        maxValue: 28
                        stepSize: 2
                        isInt: true
                        label: Math.round(Config.floatSnapGap) + "px"
                        accessibleName: "Snapped window gap"
                        onChanged: (v) => HyprSettings.setConfig("floatSnapGap", Math.round(v), "Snapped Window Gap")
                    }
                }

                LayoutPrefRow {
                    objectName: "setting-item:float_snap_autocommit"
                    listPosition: "last"
                    title: "Snap Hover Auto-Commit"
                    desc: "Delay before a hovered snap zone commits automatically (0 = off)"
                    highlighted: root.highlightedItemId === "float_snap_autocommit"

                    LayoutSliderPill {
                        value: Config.floatSnapAutoCommitMs
                        minValue: 0
                        maxValue: 4000
                        stepSize: 250
                        isInt: true
                        label: Math.round(Config.floatSnapAutoCommitMs) + "ms"
                        accessibleName: "Snap hover auto-commit delay"
                        onChanged: (v) => HyprSettings.setConfig("floatSnapAutoCommitMs", Math.round(v), "Snap Hover Auto-Commit")
                    }
                }
            }
        }
    }

    // =========================================================================
    // REUSABLE SUB-COMPONENTS
    // =========================================================================
    component VisualToggleTile: Rectangle {
        id: vt
        property string title: ""
        property string subtitle: ""
        property bool checked: false
        property bool highlighted: false
        property alias preview: previewBox.data
        signal toggled()

        implicitHeight: vtCol.implicitHeight + 20
        radius: Theme.appCardRadius
        color: vt.checked
            ? Theme.alpha(Theme.primary, 0.10)
            : (vtHover.hovered ? Theme.surfaceContainerHigh : Theme.surfaceContainer)
        border.width: (vt.highlighted || vt.checked) ? 2 : 1
        border.color: (vt.highlighted || vt.checked) ? Theme.primary : Theme.outline_variant

        Behavior on color { ColorAnimation { duration: 120 } }
        Behavior on border.color { ColorAnimation { duration: 120 } }

        HoverHandler { id: vtHover }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: vt.toggled()
        }

        ColumnLayout {
            id: vtCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: 10
            spacing: 8

            Rectangle {
                id: previewBox
                Layout.fillWidth: true
                Layout.preferredHeight: 52
                radius: Theme.appControlRadius
                color: Theme.background
                border.width: 1
                border.color: Theme.outline_variant
                clip: true
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Text {
                        Layout.fillWidth: true
                        text: vt.title
                        color: vt.checked ? Theme.primary : Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.bold: true
                        elide: Text.ElideRight
                    }
                    Text {
                        text: vt.checked ? "ON" : "OFF"
                        color: vt.checked ? Theme.primary : Theme.outline
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(9)
                        font.bold: true
                    }
                }
                Text {
                    Layout.fillWidth: true
                    text: vt.subtitle
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                    elide: Text.ElideRight
                }
            }
        }
    }

    component SnapSplitTile: Rectangle {
        id: st
        property string label: ""
        property var ratios: [0.5, 0.5]
        property bool selected: false
        signal picked()

        implicitHeight: 56
        radius: Theme.appControlRadius
        color: st.selected ? Theme.alpha(Theme.primary, 0.14) : Theme.background
        border.width: st.selected ? 2 : 1
        border.color: st.selected ? Theme.primary : Theme.outline_variant

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: st.picked()
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 6
            spacing: 4

            Row {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 3
                Repeater {
                    model: st.ratios
                    Rectangle {
                        required property real modelData
                        required property int index
                        width: Math.max(8, (parent.width - (st.ratios.length - 1) * 3) * modelData)
                        height: parent.height
                        radius: Theme.windowRounding
                        color: index === 0
                            ? (st.selected ? Theme.alpha(Theme.primary, 0.45) : Theme.surfaceContainerHighest)
                            : Theme.alpha(Theme.surfaceContainerHigh, 0.85)
                        border.width: 1
                        border.color: st.selected ? Theme.primary : Theme.outline_variant
                    }
                }
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: st.label
                color: st.selected ? Theme.primary : Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                font.bold: st.selected
            }
        }
    }
}
