import QtQuick
import QtQuick.Layouts
import "../popups"
import ".."

// Base UI Hyprland Window Rules editor.
// Workspace layouts live in Layout & Snap; this pane focuses solely on per-window rules
// with dropdown selectors, live running-app picker, behavior chips, opacity slider, and inline editing.
ColumnLayout {
    id: root

    property string editingRuleId: ""
    property string selectedRunningApp: ""
    property string winPlacement: "float" // "default" | "float" | "tile" | "maximize" | "fullscreen"
    property int winTargetWs: 0
    property bool winSilent: false
    property real winOpacity: 1.0
    property string winSizePreset: "default" // "default" | "compact" | "medium" | "large" | "custom"
    property string winIdleInhibit: ""       // "" | "focus" | "fullscreen" | "always"
    property bool flagCenter: true
    property bool flagPin: false
    property bool flagNoBlur: false
    property bool flagNoAnim: false
    property bool flagNoShadow: false
    property bool flagStayFocused: false
    property string filterQuery: ""

    readonly property int workspaceCount: Math.max(1, Math.min(10, Math.round(Number(Config.workspaceCount) || 5)))

    readonly property var placementOptions: [
        { v: "default",    l: "Default (Inherit)" },
        { v: "float",      l: "Float" },
        { v: "tile",       l: "Force Tile" },
        { v: "maximize",   l: "Maximize" },
        { v: "fullscreen", l: "Fullscreen" }
    ]

    readonly property var workspaceOptions: {
        const out = [{ v: 0, l: "Any Workspace" }];
        for (let i = 1; i <= root.workspaceCount; i++) {
            out.push({ v: i, l: "Workspace " + i });
        }
        return out;
    }

    readonly property var sizePresetOptions: [
        { v: "default", l: "Default Size" },
        { v: "compact", l: "Compact (760 × 520)" },
        { v: "medium",  l: "Medium (1000 × 680)" },
        { v: "large",   l: "Large (1280 × 800)" },
        { v: "custom",  l: "Custom Dimensions…" }
    ]

    readonly property var idleInhibitOptions: [
        { v: "",           l: "Default" },
        { v: "focus",      l: "While Focused" },
        { v: "fullscreen", l: "In Fullscreen" },
        { v: "always",     l: "Always" }
    ]

    readonly property var runningAppOptions: {
        const out = [{ v: "", l: "Pick a running app…" }];
        const seen = {};
        const list = ShellState.hyprClients || [];
        for (let i = 0; i < list.length; i++) {
            const cls = String(list[i].className || list[i].initialClass || "").trim();
            if (!cls || seen[cls]) continue;
            seen[cls] = true;
            const title = String(list[i].title || "").trim();
            const shortTitle = title.length > 26 ? (title.slice(0, 26) + "…") : title;
            out.push({ v: cls, l: shortTitle ? (cls + " (" + shortTitle + ")") : cls });
        }
        return out;
    }

    readonly property var filteredRules: {
        const all = Array.isArray(Config.customWindowRules) ? Config.customWindowRules : [];
        const q = root.filterQuery.trim().toLowerCase();
        if (q.length === 0) return all;
        return all.filter(r => {
            if (!r) return false;
            const hay = (String(r.matchClass || "") + " " + String(r.matchTitle || "") + " " + root.ruleSummary(r)).toLowerCase();
            return hay.indexOf(q) >= 0;
        });
    }

    spacing: 18

    function _sizeForPreset(preset) {
        if (preset === "compact") return { w: 760, h: 520 };
        if (preset === "medium") return { w: 1000, h: 680 };
        if (preset === "large") return { w: 1280, h: 800 };
        return { w: 0, h: 0 };
    }

    function _presetFromDims(w, h) {
        if (w <= 0 || h <= 0) return "default";
        if (w === 760 && h === 520) return "compact";
        if (w === 1000 && h === 680) return "medium";
        if (w === 1280 && h === 800) return "large";
        return "custom";
    }

    function resetEditor() {
        root.editingRuleId = "";
        root.selectedRunningApp = "";
        ruleClassIn.text = "";
        ruleTitleIn.text = "";
        root.winPlacement = "float";
        root.winTargetWs = 0;
        root.winSilent = false;
        root.winOpacity = 1.0;
        root.winSizePreset = "default";
        root.winIdleInhibit = "";
        ruleWIn.text = "";
        ruleHIn.text = "";
        root.flagCenter = true;
        root.flagPin = false;
        root.flagNoBlur = false;
        root.flagNoAnim = false;
        root.flagNoShadow = false;
        root.flagStayFocused = false;
    }

    function editRule(r) {
        if (!r) return;
        root.editingRuleId = String(r.id || "");
        root.selectedRunningApp = "";
        ruleClassIn.text = String(r.matchClass || "");
        ruleTitleIn.text = String(r.matchTitle || "");
        let pl = String(r.placement || "");
        if (!pl) pl = r.floating ? "float" : (r.tile ? "tile" : "default");
        root.winPlacement = pl;
        root.winTargetWs = Math.max(0, Math.min(root.workspaceCount, Math.round(Number(r.workspace) || 0)));
        root.winSilent = !!r.silent;
        root.winOpacity = (Number(r.opacity) >= 0.4 && Number(r.opacity) <= 1.0) ? Number(r.opacity) : 1.0;
        const rw = Math.round(Number(r.width) || 0);
        const rh = Math.round(Number(r.height) || 0);
        root.winSizePreset = root._presetFromDims(rw, rh);
        ruleWIn.text = rw > 0 ? String(rw) : "";
        ruleHIn.text = rh > 0 ? String(rh) : "";
        root.winIdleInhibit = String(r.idleInhibit || "");
        root.flagCenter = !!r.center;
        root.flagPin = !!r.pin;
        root.flagNoBlur = !!r.noBlur;
        root.flagNoAnim = !!r.noAnim;
        root.flagNoShadow = !!r.noShadow;
        root.flagStayFocused = !!r.stayFocused;
    }

    function submitWindowRule() {
        const cls = ruleClassIn.text.trim();
        const tit = ruleTitleIn.text.trim();
        if (cls.length === 0 && tit.length === 0) return;

        let rw = 0;
        let rh = 0;
        if (root.winSizePreset === "custom") {
            rw = parseInt(ruleWIn.text || "0", 10) || 0;
            rh = parseInt(ruleHIn.text || "0", 10) || 0;
        } else {
            const sz = root._sizeForPreset(root.winSizePreset);
            rw = sz.w;
            rh = sz.h;
        }

        const payload = {
            matchClass: cls,
            matchTitle: tit,
            placement: root.winPlacement,
            floating: root.winPlacement === "float",
            tile: root.winPlacement === "tile",
            center: root.flagCenter,
            pin: root.flagPin,
            noBlur: root.flagNoBlur,
            noAnim: root.flagNoAnim,
            noShadow: root.flagNoShadow,
            stayFocused: root.flagStayFocused,
            idleInhibit: root.winIdleInhibit,
            workspace: root.winTargetWs,
            silent: root.winTargetWs > 0 && root.winSilent,
            opacity: Math.round(root.winOpacity * 100) / 100,
            width: rw,
            height: rh
        };

        if (root.editingRuleId.length > 0) {
            HyprSettings.updateWindowRule(root.editingRuleId, payload);
        } else {
            HyprSettings.addWindowRule(payload);
        }
        root.resetEditor();
    }

    function ruleSummary(r) {
        if (!r) return "";
        const tags = [];
        let pl = String(r.placement || "");
        if (!pl) pl = r.floating ? "float" : (r.tile ? "tile" : "default");
        const plLabels = { float: "Float", tile: "Force Tile", maximize: "Maximize", fullscreen: "Fullscreen" };
        if (plLabels[pl]) tags.push(plLabels[pl]);
        if (r.center) tags.push("Center");
        if (r.pin) tags.push("Pin");
        if (r.noBlur) tags.push("No Blur");
        if (r.noAnim) tags.push("No Anim");
        if (r.noShadow) tags.push("No Shadow");
        if (r.stayFocused) tags.push("Stay Focused");
        if (r.idleInhibit) tags.push("Idle Inhibit: " + r.idleInhibit);
        if (Number(r.workspace) > 0) {
            tags.push("WS " + r.workspace + (r.silent ? " (silent)" : ""));
        }
        if (Number(r.width) >= 120 && Number(r.height) >= 120) {
            tags.push(r.width + "×" + r.height);
        }
        if (Number(r.opacity) > 0 && Number(r.opacity) < 0.995) {
            tags.push(Math.round(Number(r.opacity) * 100) + "% opacity");
        }
        return tags.length > 0 ? tags.join(" · ") : "Default behavior";
    }

    // ---- RULE EDITOR CARD ----
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.leftMargin: 4
                text: root.editingRuleId.length > 0 ? "Edit Window Rule" : "Add Window Rule"
                color: Theme.primary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
            }
            Item { Layout.fillWidth: true }
            BaseButton {
                visible: root.editingRuleId.length > 0
                variant: "text"
                size: "xs"
                icon: "x"
                label: "Cancel Edit"
                onClicked: root.resetEditor()
            }
        }

        BaseCard {
            variant: "outlined"
            padding: 16
            spacing: 14

            // Running app quick-pick dropdown
            RowLayout {
                visible: root.runningAppOptions.length > 1
                Layout.fillWidth: true
                spacing: 10

                Text {
                    text: "Running App"
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.weight: Font.Medium
                }

                BaseDropdown {
                    Layout.fillWidth: true
                    fillWidth: true
                    controlHeight: 34
                    icon: "layout-grid"
                    options: root.runningAppOptions
                    currentValue: root.selectedRunningApp
                    accessibleName: "Pick running application"
                    onSelected: (v) => {
                        const cls = String(v || "").trim();
                        root.selectedRunningApp = cls;
                        if (cls.length > 0) ruleClassIn.text = cls;
                    }
                }
            }

            // Match Class + Match Title BaseTextFields
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                BaseTextField {
                    id: ruleClassIn
                    Layout.fillWidth: true
                    fieldHeight: 36
                    leadingIcon: "app-window"
                    placeholder: "App class (e.g. pavucontrol, firefox)…"
                    onAccepted: root.submitWindowRule()
                }

                BaseTextField {
                    id: ruleTitleIn
                    Layout.fillWidth: true
                    fieldHeight: 36
                    leadingIcon: "pencil"
                    placeholder: "Window title contains (optional)…"
                    onAccepted: root.submitWindowRule()
                }
            }

            // Placement + Target Workspace dropdowns
            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: 12
                rowSpacing: 12

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Text {
                        text: "Window Mode"
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        font.weight: Font.Medium
                    }
                    BaseDropdown {
                        fillWidth: true
                        controlHeight: 34
                        icon: "layers"
                        options: root.placementOptions
                        currentValue: root.winPlacement
                        accessibleName: "Window placement mode"
                        onSelected: (v) => root.winPlacement = String(v)
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Text {
                        text: "Target Workspace"
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        font.weight: Font.Medium
                    }
                    BaseDropdown {
                        fillWidth: true
                        controlHeight: 34
                        icon: "layout-dashboard"
                        options: root.workspaceOptions
                        currentValue: root.winTargetWs
                        accessibleName: "Target workspace"
                        onSelected: (v) => root.winTargetWs = Number(v) || 0
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Text {
                        text: "Window Size"
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        font.weight: Font.Medium
                    }
                    BaseDropdown {
                        fillWidth: true
                        controlHeight: 34
                        icon: "fullscreen"
                        options: root.sizePresetOptions
                        currentValue: root.winSizePreset
                        accessibleName: "Window size preset"
                        onSelected: (v) => {
                            root.winSizePreset = String(v);
                            if (root.winSizePreset !== "custom") {
                                const sz = root._sizeForPreset(root.winSizePreset);
                                ruleWIn.text = sz.w > 0 ? String(sz.w) : "";
                                ruleHIn.text = sz.h > 0 ? String(sz.h) : "";
                            }
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Text {
                        text: "Idle Inhibit"
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        font.weight: Font.Medium
                    }
                    BaseDropdown {
                        fillWidth: true
                        controlHeight: 34
                        icon: "coffee"
                        options: root.idleInhibitOptions
                        currentValue: root.winIdleInhibit
                        accessibleName: "Idle inhibit behavior"
                        onSelected: (v) => root.winIdleInhibit = String(v)
                    }
                }
            }

            // Custom W x H dimensions when Size Preset === "custom"
            RowLayout {
                visible: root.winSizePreset === "custom"
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: "Custom Size (px):"
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                }

                BaseTextField {
                    id: ruleWIn
                    Layout.fillWidth: false
                    Layout.preferredWidth: 100
                    fieldHeight: 32
                    placeholder: "Width"
                    Component.onCompleted: inputItem.validator = wVal
                    IntValidator { id: wVal; bottom: 120; top: 3840 }
                }

                Text {
                    text: "×"
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }

                BaseTextField {
                    id: ruleHIn
                    Layout.fillWidth: false
                    Layout.preferredWidth: 100
                    fieldHeight: 32
                    placeholder: "Height"
                    Component.onCompleted: inputItem.validator = hVal
                    IntValidator { id: hVal; bottom: 120; top: 2160 }
                }

                Item { Layout.fillWidth: true }
            }

            // Behavior filter chips (BaseChip)
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: "Behavior Flags"
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                    font.weight: Font.Medium
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: 6

                    BaseChip {
                        label: "Center"
                        selected: root.flagCenter
                        onClicked: root.flagCenter = !root.flagCenter
                    }
                    BaseChip {
                        label: "Pin (All WS)"
                        selected: root.flagPin
                        onClicked: root.flagPin = !root.flagPin
                    }
                    BaseChip {
                        label: "No Blur"
                        selected: root.flagNoBlur
                        onClicked: root.flagNoBlur = !root.flagNoBlur
                    }
                    BaseChip {
                        label: "No Animation"
                        selected: root.flagNoAnim
                        onClicked: root.flagNoAnim = !root.flagNoAnim
                    }
                    BaseChip {
                        label: "No Shadow"
                        selected: root.flagNoShadow
                        onClicked: root.flagNoShadow = !root.flagNoShadow
                    }
                    BaseChip {
                        label: "Stay Focused"
                        selected: root.flagStayFocused
                        onClicked: root.flagStayFocused = !root.flagStayFocused
                    }
                    BaseChip {
                        visible: root.winTargetWs > 0
                        label: "Open Silently"
                        selected: root.winSilent
                        onClicked: root.winSilent = !root.winSilent
                    }
                }
            }

            // Opacity slider + Submit button
            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Text {
                    text: "Opacity"
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                    font.weight: Font.Medium
                }

                BaseSlider {
                    Layout.fillWidth: true
                    Layout.maximumWidth: 200
                    minValue: 0.4
                    maxValue: 1.0
                    stepSize: 0.05
                    value: root.winOpacity
                    showValueBubble: true
                    valueLabel: Math.round(root.winOpacity * 100) + "%"
                    accessibleName: "Window rule opacity"
                    onMoved: (v) => root.winOpacity = Math.round(v * 20) / 20
                }

                Text {
                    Layout.preferredWidth: 38
                    text: Math.round(root.winOpacity * 100) + "%"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                    font.bold: true
                }

                Item { Layout.fillWidth: true }

                BaseButton {
                    variant: "filled"
                    size: "sm"
                    icon: root.editingRuleId.length > 0 ? "save" : "plus"
                    label: root.editingRuleId.length > 0 ? "Save Changes" : "Add Window Rule"
                    enabled: ruleClassIn.text.trim().length > 0 || ruleTitleIn.text.trim().length > 0
                    onClicked: root.submitWindowRule()
                }
            }
        }
    }

    // ---- ACTIVE WINDOW RULES LIST (Base UI Segmented List) ----
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Text {
                Layout.leftMargin: 4
                text: "Active Window Rules"
                color: Theme.primary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
            }

            Item { Layout.fillWidth: true }

            BaseSearchBar {
                visible: Array.isArray(Config.customWindowRules) && Config.customWindowRules.length > 0
                Layout.fillWidth: false
                Layout.preferredWidth: 200
                barHeight: 30
                placeholder: "Filter rules…"
                onEdited: (txt) => root.filterQuery = txt
            }
        }

        ColumnLayout {
            visible: root.filteredRules.length > 0
            Layout.fillWidth: true
            spacing: Theme.appListGap

            Repeater {
                model: root.filteredRules
                delegate: BaseListItem {
                    id: rRow
                    required property var modelData
                    required property int index
                    readonly property bool enabledFlag: modelData && modelData.enabled !== false
                    readonly property bool isEditing: root.editingRuleId === String(modelData.id || "")
                    readonly property int totalCount: root.filteredRules.length

                    position: totalCount <= 1 ? "single"
                        : (index === 0 ? "first" : (index === totalCount - 1 ? "last" : "middle"))
                    showDivider: index < totalCount - 1
                    selected: isEditing
                    opacity: enabledFlag ? 1.0 : 0.55
                    leadingIcon: "app-window"
                    leadingIconBadge: true
                    headline: {
                        const c = String(rRow.modelData.matchClass || "");
                        const t = String(rRow.modelData.matchTitle || "");
                        if (c && t) return c + " — \"" + t + "\"";
                        return c || t || "Rule";
                    }
                    supportingText: root.ruleSummary(rRow.modelData)

                    BaseIconButton {
                        icon: "pencil"
                        variant: rRow.isEditing ? "filled" : "tonal"
                        buttonSize: 30
                        iconSize: Theme.sf(14)
                        accessibleName: "Edit window rule"
                        onClicked: root.editRule(rRow.modelData)
                    }

                    BaseSwitch {
                        checked: rRow.enabledFlag
                        onToggled: HyprSettings.toggleWindowRule(rRow.modelData.id)
                    }

                    BaseIconButton {
                        icon: "trash-2"
                        variant: "standard"
                        danger: true
                        buttonSize: 30
                        iconSize: Theme.sf(14)
                        accessibleName: "Delete window rule"
                        onClicked: {
                            if (root.editingRuleId === String(rRow.modelData.id || "")) root.resetEditor();
                            HyprSettings.removeWindowRule(rRow.modelData.id);
                        }
                    }
                }
            }
        }

        BaseCard {
            visible: root.filteredRules.length === 0
            variant: "outlined"
            padding: 20

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: (Array.isArray(Config.customWindowRules) && Config.customWindowRules.length > 0)
                    ? "No window rules match your filter"
                    : "No custom window rules configured yet"
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
            }
        }
    }
}
