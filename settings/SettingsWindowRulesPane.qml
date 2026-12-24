import QtQuick
import QtQuick.Layouts
import "../popups"
import ".."

// Rich GNOME PreferencesPage-styled Hyprland Window & Workspace Rules editor.
ColumnLayout {
    id: root

    property string tab: "windows" // "windows" | "workspaces"
    property int winTargetWs: 0
    property bool winSilent: false
    property real winOpacity: 1.0
    property int wsRuleNum: 1
    property string wsRuleLayout: "lua:floating"
    property bool wsRulePersistent: false

    spacing: 18

    // ---- TAB SWITCHER (Window Rules | Workspace Rules) ----
    RowLayout {
        Layout.fillWidth: true
        spacing: 0

        TabPill {
            Layout.fillWidth: true
            label: "Window Rules"
            icon: "window"
            active: root.tab === "windows"
            onClicked: root.tab = "windows"
        }

        TabPill {
            Layout.fillWidth: true
            label: "Workspace Rules"
            icon: "dashboard"
            active: root.tab === "workspaces"
            onClicked: root.tab = "workspaces"
        }
    }

    // =========================================================================
    // TAB 1: WINDOW RULES
    // =========================================================================
    ColumnLayout {
        visible: root.tab === "windows"
        Layout.fillWidth: true
        spacing: 18

        // ---- ADD WINDOW RULE CARD ----
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: "Add Window Rule"
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: addWinCol.implicitHeight + 28
                radius: Theme.cardRadius
                color: Theme.surface
                border.width: 1
                border.color: Theme.outline_variant

                ColumnLayout {
                    id: addWinCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    spacing: 12

                    // Quick-pick running app classes
                    ColumnLayout {
                        visible: ShellState.hyprClients.length > 0
                        Layout.fillWidth: true
                        spacing: 5

                        Text {
                            text: "Pick from running apps:"
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                        }

                        Flow {
                            Layout.fillWidth: true
                            spacing: 5

                            Repeater {
                                model: {
                                    const seen = {};
                                    const out = [];
                                    const list = ShellState.hyprClients || [];
                                    for (let i = 0; i < list.length && out.length < 8; i++) {
                                        const cls = String(list[i].className || list[i].initialClass || "").trim();
                                        if (cls && !seen[cls]) {
                                            seen[cls] = true;
                                            out.push(cls);
                                        }
                                    }
                                    return out;
                                }
                                delegate: Rectangle {
                                    id: pickChip
                                    required property string modelData
                                    width: pickLbl.implicitWidth + 14
                                    height: 24
                                    radius: Theme.controlRadius
                                    color: pickM.containsMouse ? Theme.primaryContainer : Theme.surfaceContainerLow
                                    border.width: 1
                                    border.color: pickM.containsMouse ? Theme.primary : Theme.outline_variant

                                    Text {
                                        id: pickLbl
                                        anchors.centerIn: parent
                                        text: pickChip.modelData
                                        color: pickM.containsMouse ? Theme.primary : Theme.on_surface_variant
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.sf(10)
                                    }

                                    MouseArea {
                                        id: pickM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: ruleClassIn.text = pickChip.modelData
                                    }
                                }
                            }
                        }
                    }

                    // Match Class + Match Title inputs
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        FieldBox {
                            Layout.fillWidth: true
                            placeholder: "App class (e.g. pavucontrol, firefox)…"
                            inputItem: ruleClassIn
                            TextInput {
                                id: ruleClassIn
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                verticalAlignment: TextInput.AlignVCenter
                                clip: true
                                color: Theme.foreground
                                selectionColor: Theme.alpha(Theme.primary, 0.35)
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                onAccepted: root.submitWindowRule()
                            }
                        }

                        FieldBox {
                            Layout.fillWidth: true
                            placeholder: "Title contains (optional)…"
                            inputItem: ruleTitleIn
                            TextInput {
                                id: ruleTitleIn
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                verticalAlignment: TextInput.AlignVCenter
                                clip: true
                                color: Theme.foreground
                                selectionColor: Theme.alpha(Theme.primary, 0.35)
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                onAccepted: root.submitWindowRule()
                            }
                        }
                    }

                    // Behavior flags
                    Flow {
                        Layout.fillWidth: true
                        spacing: 6

                        RuleFlagChip {
                            id: flagFloat
                            label: "Float"
                            checked: true
                            onToggled: if (checked) flagTile.checked = false
                        }
                        RuleFlagChip {
                            id: flagTile
                            label: "Force Tile"
                            checked: false
                            onToggled: if (checked) flagFloat.checked = false
                        }
                        RuleFlagChip { id: flagCenter; label: "Center"; checked: true }
                        RuleFlagChip { id: flagPin; label: "Pin"; checked: false }
                        RuleFlagChip { id: flagNoBlur; label: "No Blur"; checked: false }
                    }

                    // Workspace + Size + Opacity row
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            text: "Workspace:"
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                        }

                        SmallStepBtn {
                            label: "−"
                            onClicked: root.winTargetWs = Math.max(0, root.winTargetWs - 1)
                        }
                        Text {
                            Layout.preferredWidth: 44
                            horizontalAlignment: Text.AlignHCenter
                            text: root.winTargetWs === 0 ? "Any" : ("WS " + root.winTargetWs)
                            color: Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            font.bold: true
                        }
                        SmallStepBtn {
                            label: "+"
                            onClicked: root.winTargetWs = Math.min(10, root.winTargetWs + 1)
                        }

                        RuleFlagChip {
                            visible: root.winTargetWs > 0
                            label: "Silent"
                            checked: root.winSilent
                            onToggled: root.winSilent = checked
                        }

                        Item { Layout.fillWidth: true }

                        Text {
                            text: "Size:"
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                        }

                        FieldBox {
                            Layout.preferredWidth: 64
                            Layout.preferredHeight: 28
                            placeholder: "W"
                            inputItem: ruleWIn
                            TextInput {
                                id: ruleWIn
                                anchors.fill: parent
                                anchors.leftMargin: 6
                                anchors.rightMargin: 6
                                verticalAlignment: TextInput.AlignVCenter
                                horizontalAlignment: TextInput.AlignHCenter
                                clip: true
                                color: Theme.foreground
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(10)
                                validator: IntValidator { bottom: 0; top: 3840 }
                            }
                        }

                        Text { text: "×"; color: Theme.on_surface_variant; font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10) }

                        FieldBox {
                            Layout.preferredWidth: 64
                            Layout.preferredHeight: 28
                            placeholder: "H"
                            inputItem: ruleHIn
                            TextInput {
                                id: ruleHIn
                                anchors.fill: parent
                                anchors.leftMargin: 6
                                anchors.rightMargin: 6
                                verticalAlignment: TextInput.AlignVCenter
                                horizontalAlignment: TextInput.AlignHCenter
                                clip: true
                                color: Theme.foreground
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(10)
                                validator: IntValidator { bottom: 0; top: 2160 }
                            }
                        }
                    }

                    // Opacity + Submit button
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            text: "Opacity:"
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                        }

                        SmallStepBtn {
                            label: "−"
                            onClicked: root.winOpacity = Math.max(0.5, Math.round((root.winOpacity - 0.05) * 100) / 100)
                        }
                        Text {
                            Layout.preferredWidth: 42
                            horizontalAlignment: Text.AlignHCenter
                            text: Math.round(root.winOpacity * 100) + "%"
                            color: Theme.foreground
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(10)
                            font.bold: true
                        }
                        SmallStepBtn {
                            label: "+"
                            onClicked: root.winOpacity = Math.min(1.0, Math.round((root.winOpacity + 0.05) * 100) / 100)
                        }

                        Item { Layout.fillWidth: true }

                        PrimaryActionBtn {
                            label: "Add Window Rule"
                            onClicked: root.submitWindowRule()
                        }
                    }
                }
            }
        }

        // ---- ACTIVE WINDOW RULES LIST ----
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: "Active Window Rules"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                }
                Item { Layout.fillWidth: true }
                Text {
                    readonly property int ruleCount: Array.isArray(Config.customWindowRules) ? Config.customWindowRules.length : 0
                    text: ruleCount + (ruleCount === 1 ? " rule" : " rules")
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                }
            }

            Rectangle {
                Layout.fillWidth: true
                readonly property var rulesList: Array.isArray(Config.customWindowRules) ? Config.customWindowRules : []
                implicitHeight: rulesList.length > 0 ? winRulesCol.implicitHeight : 72
                radius: Theme.cardRadius
                color: Theme.surface
                border.width: 1
                border.color: Theme.outline_variant

                ColumnLayout {
                    id: winRulesCol
                    visible: parent.rulesList.length > 0
                    anchors.left: parent.left
                    anchors.right: parent.right
                    spacing: 0

                    Repeater {
                        model: Array.isArray(Config.customWindowRules) ? Config.customWindowRules : []
                        delegate: Item {
                            id: rRow
                            required property var modelData
                            required property int index
                            readonly property bool enabledFlag: modelData && modelData.enabled !== false
                            readonly property int totalCount: Array.isArray(Config.customWindowRules) ? Config.customWindowRules.length : 0

                            Layout.fillWidth: true
                            implicitHeight: 54
                            opacity: enabledFlag ? 1.0 : 0.55

                            Rectangle {
                                visible: rRow.index < rRow.totalCount - 1
                                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                                anchors.leftMargin: 16; anchors.rightMargin: 16
                                height: 1
                                color: Theme.alpha(Theme.outline_variant, 0.7)
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16; anchors.rightMargin: 14
                                spacing: 12

                                M3Icon {
                                    icon: "window"
                                    size: Theme.sf(15)
                                    color: rRow.enabledFlag ? Theme.primary : Theme.on_surface_variant
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1

                                    Text {
                                        Layout.fillWidth: true
                                        text: {
                                            const c = String(rRow.modelData.matchClass || "");
                                            const t = String(rRow.modelData.matchTitle || "");
                                            if (c && t) return c + " — \"" + t + "\"";
                                            return c || t || "Rule";
                                        }
                                        elide: Text.ElideRight
                                        color: Theme.foreground
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSize
                                        font.weight: Font.Medium
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: {
                                            const tags = [];
                                            if (rRow.modelData.floating) tags.push("Float");
                                            else if (rRow.modelData.tile) tags.push("Tile");
                                            if (rRow.modelData.center) tags.push("Center");
                                            if (rRow.modelData.pin) tags.push("Pin");
                                            if (rRow.modelData.noBlur) tags.push("No Blur");
                                            if (Number(rRow.modelData.workspace) > 0) {
                                                tags.push("WS " + rRow.modelData.workspace + (rRow.modelData.silent ? " (silent)" : ""));
                                            }
                                            if (Number(rRow.modelData.width) >= 120 && Number(rRow.modelData.height) >= 120) {
                                                tags.push(rRow.modelData.width + "×" + rRow.modelData.height);
                                            }
                                            if (Number(rRow.modelData.opacity) > 0 && Number(rRow.modelData.opacity) < 0.995) {
                                                tags.push(Math.round(Number(rRow.modelData.opacity) * 100) + "% opacity");
                                            }
                                            return tags.length > 0 ? tags.join(" · ") : "Default flags";
                                        }
                                        elide: Text.ElideRight
                                        color: Theme.on_surface_variant
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSmall
                                    }
                                }

                                ToggleSwitch {
                                    checked: rRow.enabledFlag
                                    onToggled: HyprSettings.toggleWindowRule(rRow.modelData.id)
                                }

                                DeleteIconBtn {
                                    onClicked: HyprSettings.removeWindowRule(rRow.modelData.id)
                                }
                            }
                        }
                    }
                }

                Text {
                    anchors.centerIn: parent
                    visible: parent.rulesList.length === 0
                    text: "No custom window rules configured"
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }
            }
        }
    }

    // =========================================================================
    // TAB 2: WORKSPACE RULES
    // =========================================================================
    ColumnLayout {
        visible: root.tab === "workspaces"
        Layout.fillWidth: true
        spacing: 18

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: "Configure Workspace Rule"
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: addWsCol.implicitHeight + 28
                radius: Theme.cardRadius
                color: Theme.surface
                border.width: 1
                border.color: Theme.outline_variant

                ColumnLayout {
                    id: addWsCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    spacing: 12

                    // Workspace number selector (1..10)
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            text: "Workspace:"
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                        }

                        Repeater {
                            model: 10
                            delegate: Rectangle {
                                id: wsNumChip
                                required property int index
                                readonly property int num: index + 1
                                readonly property bool active: root.wsRuleNum === num
                                Layout.preferredWidth: 28
                                Layout.preferredHeight: 26
                                radius: Theme.controlRadius
                                color: wsNumChip.active ? Theme.primary : (wsNumM.containsMouse ? Theme.surfaceContainerHigh : Theme.surfaceContainerLow)
                                border.width: 1
                                border.color: wsNumChip.active ? Theme.primary : Theme.outline_variant

                                Text {
                                    anchors.centerIn: parent
                                    text: String(wsNumChip.num)
                                    color: wsNumChip.active ? Theme.on_primary : Theme.foreground
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(10)
                                    font.bold: wsNumChip.active
                                }

                                MouseArea {
                                    id: wsNumM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.wsRuleNum = wsNumChip.num
                                }
                            }
                        }
                    }

                    // Layout + Persistent + Save
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Text {
                            text: "Layout:"
                            color: Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                        }

                        RuleFlagChip {
                            label: "Dwindle"
                            checked: root.wsRuleLayout === "dwindle"
                            onToggled: root.wsRuleLayout = "dwindle"
                        }
                        RuleFlagChip {
                            label: "Master"
                            checked: root.wsRuleLayout === "master"
                            onToggled: root.wsRuleLayout = "master"
                        }
                        RuleFlagChip {
                            label: "Scrolling"
                            checked: root.wsRuleLayout === "scrolling"
                            onToggled: root.wsRuleLayout = "scrolling"
                        }
                        RuleFlagChip {
                            label: "Floating"
                            checked: root.wsRuleLayout === "lua:floating"
                            onToggled: root.wsRuleLayout = "lua:floating"
                        }
                        RuleFlagChip {
                            label: "Persistent"
                            checked: root.wsRulePersistent
                            onToggled: root.wsRulePersistent = checked
                        }

                        Item { Layout.fillWidth: true }

                        PrimaryActionBtn {
                            label: "Save WS Rule"
                            onClicked: {
                                HyprSettings.addWorkspaceRule({
                                    workspace: root.wsRuleNum,
                                    layout: root.wsRuleLayout,
                                    persistent: root.wsRulePersistent
                                });
                            }
                        }
                    }
                }
            }
        }

        // ---- ACTIVE WORKSPACE RULES LIST ----
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: "Active Workspace Rules"
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
            }

            Rectangle {
                Layout.fillWidth: true
                readonly property var wsList: Array.isArray(Config.customWorkspaceRules) ? Config.customWorkspaceRules : []
                implicitHeight: wsList.length > 0 ? wsRulesCol.implicitHeight : 72
                radius: Theme.cardRadius
                color: Theme.surface
                border.width: 1
                border.color: Theme.outline_variant

                ColumnLayout {
                    id: wsRulesCol
                    visible: parent.wsList.length > 0
                    anchors.left: parent.left
                    anchors.right: parent.right
                    spacing: 0

                    Repeater {
                        model: Array.isArray(Config.customWorkspaceRules) ? Config.customWorkspaceRules : []
                        delegate: Item {
                            id: wRow
                            required property var modelData
                            required property int index
                            readonly property bool enabledFlag: modelData && modelData.enabled !== false
                            readonly property int totalCount: Array.isArray(Config.customWorkspaceRules) ? Config.customWorkspaceRules.length : 0

                            Layout.fillWidth: true
                            implicitHeight: 52
                            opacity: enabledFlag ? 1.0 : 0.55

                            Rectangle {
                                visible: wRow.index < wRow.totalCount - 1
                                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                                anchors.leftMargin: 16; anchors.rightMargin: 16
                                height: 1
                                color: Theme.alpha(Theme.outline_variant, 0.7)
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16; anchors.rightMargin: 14
                                spacing: 12

                                M3Icon {
                                    icon: "dashboard"
                                    size: Theme.sf(15)
                                    color: wRow.enabledFlag ? Theme.primary : Theme.on_surface_variant
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1

                                    Text {
                                        text: "Workspace " + String(wRow.modelData.workspace || 1)
                                        color: Theme.foreground
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSize
                                        font.weight: Font.Medium
                                    }

                                    Text {
                                        text: {
                                            const parts = [];
                                            const lay = String(wRow.modelData.layout || "dwindle");
                                            const names = {
                                                dwindle: "Dwindle",
                                                master: "Master",
                                                scrolling: "Scrolling",
                                                floating: "Floating",
                                                "lua:floating": "Floating"
                                            };
                                            parts.push(names[lay] || "Dwindle");
                                            if (wRow.modelData.persistent) parts.push("Persistent");
                                            return parts.join(" · ");
                                        }
                                        color: Theme.on_surface_variant
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSmall
                                    }
                                }

                                ToggleSwitch {
                                    checked: wRow.enabledFlag
                                    onToggled: HyprSettings.toggleWorkspaceRule(wRow.modelData.id)
                                }

                                DeleteIconBtn {
                                    onClicked: HyprSettings.removeWorkspaceRule(wRow.modelData.id)
                                }
                            }
                        }
                    }
                }

                Text {
                    anchors.centerIn: parent
                    visible: parent.wsList.length === 0
                    text: "No custom workspace rules configured"
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }
            }
        }
    }

    function submitWindowRule() {
        const cls = ruleClassIn.text.trim();
        const tit = ruleTitleIn.text.trim();
        if (cls.length === 0 && tit.length === 0) return;
        HyprSettings.addWindowRule({
            matchClass: cls,
            matchTitle: tit,
            floating: flagFloat.checked,
            tile: flagTile.checked,
            center: flagCenter.checked,
            pin: flagPin.checked,
            noBlur: flagNoBlur.checked,
            workspace: root.winTargetWs,
            silent: root.winSilent,
            opacity: root.winOpacity,
            width: parseInt(ruleWIn.text || "0", 10) || 0,
            height: parseInt(ruleHIn.text || "0", 10) || 0
        });
        ruleClassIn.text = "";
        ruleTitleIn.text = "";
        ruleWIn.text = "";
        ruleHIn.text = "";
        root.winTargetWs = 0;
        root.winSilent = false;
        root.winOpacity = 1.0;
    }

    component TabPill: Rectangle {
        id: tp
        property string label: ""
        property string icon: ""
        property bool active: false
        signal clicked()
        Layout.preferredHeight: 34
        color: tp.active ? Theme.primaryContainer : (tpM.containsMouse ? Theme.surfaceContainerHigh : Theme.surface)
        border.width: 1
        border.color: tp.active ? Theme.primary : Theme.outline_variant
        RowLayout {
            anchors.centerIn: parent
            spacing: 6
            M3Icon { icon: tp.icon; size: Theme.sf(13); color: tp.active ? Theme.primary : Theme.on_surface_variant }
            Text {
                text: tp.label
                color: tp.active ? Theme.primary : Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: tp.active
            }
        }
        MouseArea {
            id: tpM
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tp.clicked()
        }
    }

    component FieldBox: Rectangle {
        id: fb
        property string placeholder: ""
        property var inputItem: null
        Layout.preferredHeight: 36
        radius: Theme.controlRadius
        color: Theme.surfaceContainerLowest
        border.width: (fb.inputItem && fb.inputItem.activeFocus) ? 2 : 1
        border.color: (fb.inputItem && fb.inputItem.activeFocus) ? Theme.primary : Theme.outline_variant
        Behavior on border.color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
        Text {
            visible: fb.inputItem ? (fb.inputItem.text.length === 0) : false
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.leftMargin: 10
            text: fb.placeholder
            color: Theme.on_surface_variant
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(10)
        }
    }

    component SmallStepBtn: M3IconButton {
        property string label: ""
        icon: label === "+" ? "add" : "remove"
        variant: "tonal"
        buttonSize: 28
        iconSize: Theme.sf(14)
    }

    component PrimaryActionBtn: M3Button {
        variant: "filled"
        size: "sm"
    }

    component DeleteIconBtn: M3IconButton {
        icon: "delete"
        variant: "outlined"
        danger: true
        buttonSize: 28
        iconSize: Theme.sf(14)
        accessibleName: "Delete rule"
    }

    component RuleFlagChip: M3Chip {
        id: rfc
        property bool checked: false
        signal toggled()
        variant: "filter"
        selected: rfc.checked
        chipHeight: 28
        onClicked: {
            rfc.checked = !rfc.checked;
            rfc.toggled();
        }
    }
}
