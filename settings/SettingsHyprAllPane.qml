import QtQuick
import QtQuick.Layouts
import Quickshell
import "../popups"
import ".."
import "../services"

// Dynamic Base UI Hyprland Settings Serializer ("General Settings").
// Introspects ALL live Hyprland options via `hyprctl descriptions -j` and renders
// typed Base UI controls (switches, dropdowns, sliders, color/string BaseDialog editors)
// with instant search, section chips, modified filter, custom option creation, and live sync.
Item {
    id: root

    property string categoryFilter: ""   // e.g. "appearance", "layout", "mouse", ... ("" = all categories, e.g. global search)
    property string externalQuery: ""    // passed from Settings global search bar
    property string activeSection: "all"
    property string filterQuery: ""
    property bool modifiedOnly: false

    readonly property bool isGlobalSearch: externalQuery.trim().length > 0 && categoryFilter.length === 0
    readonly property string effectiveQuery: externalQuery.trim().length > 0 ? externalQuery : filterQuery

    onCategoryFilterChanged: {
        root.activeSection = "all";
        root.filterQuery = "";
        root.modifiedOnly = false;
    }

    // BaseDialog editor state (for int/float sliders, colors, strings/vec2, and custom options)
    property bool editDialogOpen: false
    property var editOption: null
    property string editDraftText: ""
    property real editDraftNum: 0

    // BaseDialog: Create / Set any custom Hyprland setting
    property bool customDialogOpen: false
    property string customPathDraft: ""
    property string customValueDraft: ""

    // BaseDialog: Reset all Hyprland overrides confirmation
    property bool confirmResetAllOpen: false

    Component.onCompleted: {
        if (!HyprSettings.descriptionsLoaded || HyprSettings.allDescriptions.length === 0) {
            HyprSettings.refreshDescriptions();
        }
    }

    function isModified(opt) {
        if (!opt) return false;
        const hasOv = !!(HyprSettings.overrides && Object.prototype.hasOwnProperty.call(HyprSettings.overrides, opt.luaPath));
        if (hasOv) return true;
        return String(opt.currentVal) !== String(opt.defaultVal);
    }

    readonly property var categoryOptions: {
        const all = Array.isArray(HyprSettings.allDescriptions) ? HyprSettings.allDescriptions : [];
        const cat = root.categoryFilter;
        if (!cat) return all;
        const out = [];
        for (let i = 0; i < all.length; i++) {
            if (all[i] && all[i].category === cat) out.push(all[i]);
        }
        return out;
    }

    readonly property var categorySubSections: {
        const list = root.categoryOptions;
        const counts = {};
        const order = [];
        for (let i = 0; i < list.length; i++) {
            const opt = list[i];
            if (!opt) continue;
            const grp = opt.subGroup ? (opt.section + ":" + opt.subGroup) : opt.section;
            if (!counts[grp]) {
                counts[grp] = 0;
                order.push(grp);
            }
            counts[grp]++;
        }
        const out = [];
        for (let j = 0; j < order.length; j++) {
            const k = order[j];
            const lbl = k.replace(/:/g, " · ").replace(/[_-]+/g, " ").replace(/\b\w/g, c => c.toUpperCase());
            out.push({ id: k, label: lbl, count: counts[k] });
        }
        return out;
    }

    readonly property int modifiedCount: {
        const all = root.categoryOptions;
        const _ov = HyprSettings.overrides;
        let c = 0;
        for (let i = 0; i < all.length; i++) {
            if (root.isModified(all[i])) c++;
        }
        return c;
    }

    readonly property var filteredOptions: {
        const all = root.categoryOptions;
        const _ov = HyprSettings.overrides;
        const sec = root.activeSection;
        const q = root.effectiveQuery.trim().toLowerCase();
        const modOnly = root.modifiedOnly;
        const out = [];
        for (let i = 0; i < all.length; i++) {
            const opt = all[i];
            if (!opt) continue;
            const grp = opt.subGroup ? (opt.section + ":" + opt.subGroup) : opt.section;
            if (sec !== "all" && grp !== sec && opt.section !== sec) continue;
            if (modOnly && !root.isModified(opt)) continue;
            if (q.length > 0) {
                const hay = (opt.colonName + " " + opt.label + " " + opt.description + " " + opt.section + " " + opt.category).toLowerCase();
                if (hay.indexOf(q) < 0) continue;
            }
            out.push(opt);
        }
        return out;
    }

    function openEditDialog(opt) {
        if (!opt) return;
        root.editOption = opt;
        root.editDraftText = String(opt.currentVal === undefined || opt.currentVal === null ? "" : opt.currentVal);
        root.editDraftNum = Number(opt.currentVal) || 0;
        root.editDialogOpen = true;
    }

    function commitEditDialog() {
        if (!root.editOption) return;
        const opt = root.editOption;
        if (opt.kind === "int" || opt.kind === "float") {
            const parsed = Number(root.editDraftText);
            const val = isNaN(parsed) ? root.editDraftNum : parsed;
            HyprSettings.setDynamicHypr(opt.colonName, val, opt.label);
        } else {
            HyprSettings.setDynamicHypr(opt.colonName, root.editDraftText.trim(), opt.label);
        }
        root.editDialogOpen = false;
        Notify.status(opt.label + " updated");
    }

    function commitCustomDialog() {
        const rawPath = root.customPathDraft.trim().replace(/\./g, ":");
        const rawVal = root.customValueDraft.trim();
        if (!rawPath || rawPath.indexOf(":") < 0) return;
        let typed = rawVal;
        if (rawVal === "true") typed = true;
        else if (rawVal === "false") typed = false;
        else if (/^-?\d+(\.\d+)?$/.test(rawVal)) typed = Number(rawVal);
        HyprSettings.setDynamicHypr(rawPath, typed, rawPath);
        root.customDialogOpen = false;
        root.customPathDraft = "";
        root.customValueDraft = "";
        Notify.status("Set " + rawPath + " = " + rawVal);
    }

    function swatchColorFor(raw) {
        const s = String(raw || "").trim();
        const m8 = s.match(/(?:0x|rgba\(|rgb\()?([0-9a-fA-F]{8})/);
        if (m8) return "#" + m8[1].slice(2, 8);
        const m6 = s.match(/#?([0-9a-fA-F]{6})/);
        if (m6) return "#" + m6[1];
        return Theme.primary;
    }

    visible: root.categoryOptions.length > 0 && (!root.isGlobalSearch || root.filteredOptions.length > 0)
    implicitHeight: visible ? mainCol.implicitHeight : 0

    ColumnLayout {
        id: mainCol
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 12

        // Section heading
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 8
            spacing: 8

            Text {
                Layout.fillWidth: true
                Layout.leftMargin: 4
                text: root.isGlobalSearch
                    ? ("Hyprland Compositor Matches (" + root.filteredOptions.length + ")")
                    : ("Hyprland Compositor Settings (" + root.categoryOptions.length + ")")
                color: Theme.primary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
            }

            BaseButton {
                visible: !root.isGlobalSearch
                variant: "tonal"
                size: "xs"
                icon: "plus"
                label: "Set Option"
                onClicked: {
                    const firstSec = root.categorySubSections.length > 0 ? root.categorySubSections[0].id.split(":")[0] : "general";
                    root.customPathDraft = firstSec + ":";
                    root.customValueDraft = "";
                    root.customDialogOpen = true;
                }
            }
        }

        // ---- SEARCH & SUB-SECTION FILTER CHIPS ----
        BaseCard {
            visible: !root.isGlobalSearch
            variant: "elevated"
            padding: 14
            spacing: 10

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                BaseSearchBar {
                    Layout.fillWidth: true
                    barHeight: 34
                    placeholder: "Filter " + root.categoryOptions.length + " compositor options…"
                    onEdited: (txt) => root.filterQuery = txt
                }

                BaseIconButton {
                    icon: "refresh-cw"
                    variant: "tonal"
                    buttonSize: 32
                    iconSize: Theme.sf(15)
                    accessibleName: "Reload Hyprland config"
                    onClicked: {
                        HyprSettings.reloadHyprland();
                        HyprSettings.refreshDescriptions();
                    }
                }

                BaseIconButton {
                    visible: root.modifiedCount > 0
                    icon: "trash-2"
                    variant: "standard"
                    danger: true
                    buttonSize: 32
                    iconSize: Theme.sf(15)
                    accessibleName: "Reset all Hyprland overrides"
                    onClicked: root.confirmResetAllOpen = true
                }
            }

            // Section & Modified Filter Chips (scrollable horizontally)
            Flickable {
                visible: root.categorySubSections.length > 1 || root.modifiedCount > 0
                Layout.fillWidth: true
                Layout.preferredHeight: 32
                contentWidth: chipRow.implicitWidth
                contentHeight: 32
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Row {
                    id: chipRow
                    spacing: 6

                    BaseChip {
                        label: "All (" + root.categoryOptions.length + ")"
                        selected: root.activeSection === "all" && !root.modifiedOnly
                        onClicked: { root.activeSection = "all"; root.modifiedOnly = false; }
                    }

                    BaseChip {
                        visible: root.modifiedCount > 0
                        label: "Modified (" + root.modifiedCount + ")"
                        icon: "sliders-horizontal"
                        selected: root.modifiedOnly
                        onClicked: root.modifiedOnly = !root.modifiedOnly
                    }

                    Repeater {
                        model: root.categorySubSections
                        delegate: BaseChip {
                            required property var modelData
                            label: modelData.label + " (" + modelData.count + ")"
                            selected: root.activeSection === modelData.id
                            onClicked: root.activeSection = (root.activeSection === modelData.id ? "all" : modelData.id)
                        }
                    }
                }
            }
        }

        // ---- LOADING / EMPTY STATE ----
        BaseCard {
            visible: !HyprSettings.descriptionsLoaded || root.filteredOptions.length === 0
            variant: "outlined"
            padding: 24

            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: !HyprSettings.descriptionsLoaded
                    ? "Loading all Hyprland settings…"
                    : "No Hyprland settings match the current filter."
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
            }
        }

        // ---- SERIALIZED HYPRLAND OPTIONS LIST (Virtualized ListView for 400+ items at 60fps) ----
        ListView {
            id: optList
            visible: root.filteredOptions.length > 0
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(540, Math.max(220, contentHeight))
            spacing: Theme.appListGap
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: root.filteredOptions

            delegate: BaseListItem {
                id: optRow
                required property var modelData
                required property int index
                readonly property int totalCount: root.filteredOptions.length
                readonly property bool mod: root.isModified(modelData)

                width: optList.width
                position: totalCount <= 1 ? "single"
                    : (index === 0 ? "first" : (index === totalCount - 1 ? "last" : "middle"))
                showDivider: index < totalCount - 1
                overline: modelData.colonName + (mod ? "  ·  MODIFIED" : "")
                headline: modelData.label
                supportingText: modelData.description.length > 0
                    ? modelData.description
                    : ("Default: " + String(modelData.defaultVal))

                // 1. Boolean -> Base UI Switch
                BaseSwitch {
                    visible: optRow.modelData.kind === "bool"
                    checked: !!optRow.modelData.currentVal
                    onToggled: HyprSettings.setDynamicHypr(optRow.modelData.colonName, !optRow.modelData.currentVal, optRow.modelData.label)
                }

                // 2. Enum (map) -> Base UI Dropdown
                BaseDropdown {
                    visible: optRow.modelData.kind === "enum"
                    Layout.preferredWidth: 168
                    controlHeight: 32
                    options: optRow.modelData.map || []
                    currentValue: optRow.modelData.currentVal
                    onSelected: (v) => HyprSettings.setDynamicHypr(optRow.modelData.colonName, Number(v), optRow.modelData.label)
                }

                // 3. Int / Float -> Stepper + Value Pill (click opens BaseDialog slider editor)
                RowLayout {
                    visible: optRow.modelData.kind === "int" || optRow.modelData.kind === "float"
                    spacing: 4
                    readonly property real stepVal: optRow.modelData.kind === "float" ? 0.05 : 1

                    BaseIconButton {
                        icon: "minus"
                        variant: "tonal"
                        buttonSize: 28
                        iconSize: Theme.sf(14)
                        onClicked: {
                            let nv = (Number(optRow.modelData.currentVal) || 0) - parent.stepVal;
                            if (optRow.modelData.min !== null) nv = Math.max(optRow.modelData.min, nv);
                            HyprSettings.setDynamicHypr(optRow.modelData.colonName, nv, optRow.modelData.label);
                        }
                    }

                    BaseButton {
                        variant: "tonal"
                        size: "xs"
                        label: String(optRow.modelData.currentVal)
                        onClicked: root.openEditDialog(optRow.modelData)
                    }

                    BaseIconButton {
                        icon: "plus"
                        variant: "tonal"
                        buttonSize: 28
                        iconSize: Theme.sf(14)
                        onClicked: {
                            let nv = (Number(optRow.modelData.currentVal) || 0) + parent.stepVal;
                            if (optRow.modelData.max !== null) nv = Math.min(optRow.modelData.max, nv);
                            HyprSettings.setDynamicHypr(optRow.modelData.colonName, nv, optRow.modelData.label);
                        }
                    }
                }

                // 4. Color -> Swatch + Edit BaseDialog
                RowLayout {
                    visible: optRow.modelData.kind === "color"
                    spacing: 6

                    Rectangle {
                        width: 24; height: 24
                        radius: Theme.appPillRadius
                        color: root.swatchColorFor(optRow.modelData.currentVal)
                        border.width: 1
                        border.color: Theme.outline
                    }

                    BaseButton {
                        variant: "outlined"
                        size: "xs"
                        label: "Edit"
                        onClicked: root.openEditDialog(optRow.modelData)
                    }
                }

                // 5. String / Vec2 -> Current value pill + Edit BaseDialog
                BaseButton {
                    visible: optRow.modelData.kind === "string" || optRow.modelData.kind === "vec2"
                    variant: "tonal"
                    size: "xs"
                    label: {
                        const s = String(optRow.modelData.currentVal || "");
                        return s.length > 0 ? (s.length > 18 ? s.slice(0, 18) + "…" : s) : "(empty)";
                    }
                    onClicked: root.openEditDialog(optRow.modelData)
                }

                // Reset single option to Hyprland default
                BaseIconButton {
                    visible: optRow.mod
                    icon: "refresh-cw"
                    variant: "standard"
                    buttonSize: 28
                    iconSize: Theme.sf(14)
                    accessibleName: "Reset " + optRow.modelData.label
                    onClicked: HyprSettings.resetDynamicHypr(optRow.modelData.colonName)
                }
            }
        }
    }

    // =========================================================================
    // Base UI DIALOG 1: Edit Numeric / Color / String Hyprland Option
    // =========================================================================
    BaseDialog {
        open: root.editDialogOpen
        icon: root.editOption && root.editOption.kind === "color" ? "palette" : "sliders-horizontal"
        title: root.editOption ? root.editOption.label : "Edit Option"
        supportingText: root.editOption
            ? (root.editOption.colonName + (root.editOption.description ? ("\n" + root.editOption.description) : "") + "\nDefault: " + String(root.editOption.defaultVal))
            : ""
        confirmLabel: "Apply"
        cancelLabel: "Cancel"
        onAccepted: root.commitEditDialog()
        onRejected: root.editDialogOpen = false

        // Slider when numeric option has valid min/max bounds
        ColumnLayout {
            visible: !!root.editOption && (root.editOption.kind === "int" || root.editOption.kind === "float")
                && root.editOption.min !== null && root.editOption.max !== null
                && root.editOption.max > root.editOption.min && root.editOption.max <= 5000
            Layout.fillWidth: true
            spacing: 6

            BaseSlider {
                Layout.fillWidth: true
                minValue: root.editOption && root.editOption.min !== null ? root.editOption.min : 0
                maxValue: root.editOption && root.editOption.max !== null ? root.editOption.max : 100
                stepSize: root.editOption && root.editOption.kind === "float" ? 0.05 : 1
                value: root.editDraftNum
                showValueBubble: true
                valueLabel: root.editDraftText
                onMoved: (v) => {
                    root.editDraftNum = v;
                    root.editDraftText = root.editOption && root.editOption.kind === "float"
                        ? String(Math.round(v * 100) / 100)
                        : String(Math.round(v));
                }
            }
        }

        // Quick Theme Swatches when editing a color option
        Row {
            visible: !!root.editOption && root.editOption.kind === "color"
            spacing: 8
            Repeater {
                model: [Theme.primary, Theme.secondary, Theme.foreground, Theme.outline, Theme.surface, Theme.error]
                delegate: Rectangle {
                    required property color modelData
                    width: 28; height: 28
                    radius: Theme.appPillRadius
                    color: modelData
                    border.width: 1
                    border.color: Theme.outline
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            const hex = String(parent.color).replace("#", "");
                            root.editDraftText = "0xff" + (hex.length === 8 ? hex.slice(2) : hex);
                        }
                    }
                }
            }
        }

        BaseTextField {
            Layout.fillWidth: true
            placeholder: "Enter Hyprland value…"
            text: root.editDraftText
            onEdited: (v) => {
                root.editDraftText = v;
                const n = Number(v);
                if (!isNaN(n)) root.editDraftNum = n;
            }
            onAccepted: root.commitEditDialog()
        }
    }

    // =========================================================================
    // Base UI DIALOG 2: Create / Set Any Custom Hyprland Setting
    // =========================================================================
    BaseDialog {
        open: root.customDialogOpen
        icon: "plus"
        title: "Set Hyprland Option"
        supportingText: "Enter any Hyprland option key (e.g. decoration:blur:size or general:gaps_out) and value. It applies live and saves to dshell-overrides.lua."
        confirmLabel: "Save & Apply"
        cancelLabel: "Cancel"
        confirmEnabled: root.customPathDraft.trim().indexOf(":") > 0 && root.customValueDraft.trim().length > 0
        onAccepted: root.commitCustomDialog()
        onRejected: root.customDialogOpen = false

        BaseTextField {
            Layout.fillWidth: true
            placeholder: "Option path (e.g. decoration:blur:size)"
            text: root.customPathDraft
            onEdited: (v) => root.customPathDraft = v
        }

        BaseTextField {
            Layout.fillWidth: true
            placeholder: "Value (e.g. 8, true, 0xff7d8e82, 11 11 11 11)"
            text: root.customValueDraft
            onEdited: (v) => root.customValueDraft = v
            onAccepted: if (root.customPathDraft.trim().indexOf(":") > 0) root.commitCustomDialog()
        }
    }

    // =========================================================================
    // Base UI DIALOG 3: Confirm Reset All Hyprland Overrides
    // =========================================================================
    BaseDialog {
        open: root.confirmResetAllOpen
        icon: "trash-2"
        title: "Reset all Hyprland overrides?"
        supportingText: "This clears all Quickshell-managed Hyprland overrides in dshell-overrides.lua and reloads your base conf/*.lua files."
        confirmLabel: "Reset all"
        cancelLabel: "Cancel"
        confirmDanger: true
        onAccepted: {
            root.confirmResetAllOpen = false;
            HyprSettings.resetHyprOverrides();
            HyprSettings.refreshDescriptions();
            Notify.status("All Hyprland overrides reset");
        }
        onRejected: root.confirmResetAllOpen = false
    }
}
