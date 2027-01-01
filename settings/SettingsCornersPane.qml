import QtQuick
import QtQuick.Layouts
import Quickshell
import "../popups"
import ".."

// Base UI Corner Shortcuts preferences pane.
// Mirrors the ChromeOS / Android Desktop "Customize corner shortcuts" layout:
// interactive laptop/monitor illustration with 4 clickable corner highlights
// above a grouped Base UI list of the 4 screen corners + inline action picker.
ColumnLayout {
    id: root

    spacing: 20

    property string editingCorner: ""
    property string editingCornerTitle: ""
    property string pendingCornerAction: "none"
    property string hoveredCorner: ""

    readonly property var actionCatalog: [
        { id: "none",           label: "None (Disabled)",        icon: "x",              desc: "Do nothing when this corner is triggered" },
        { id: "control_center", label: "Control Center",         icon: "layout-dashboard", desc: "Quick settings & status toggles" },
        { id: "launcher",       label: "App Launcher",           icon: "search",         desc: "Search apps, files & actions" },
        { id: "overview",       label: "Window Overview",        icon: "app-window",     desc: "Mission Control workspace overview" },
        { id: "notifications",  label: "Notification Center",    icon: "bell",           desc: "View recent notifications" },
        { id: "peek_desktop",   label: "Peek / unpeek desktop",  icon: "monitor",        desc: "Toggle hiding active workspace windows" },
        { id: "screenshot",     label: "Screenshot & Capture",   icon: "camera",         desc: "Open capture & screen recorder" },
        { id: "clipboard",      label: "Clipboard History",      icon: "clipboard-paste", desc: "Open clipboard history launcher" },
        { id: "settings",       label: "Settings",               icon: "settings",       desc: "Open the Settings app" },
        { id: "dock",           label: "Peek Dock",              icon: "panel-bottom",   desc: "Temporarily reveal the dock" },
        { id: "lock",           label: "Lock Screen",            icon: "lock",           desc: "Lock the current session" }
    ]

    readonly property var cornerDefs: [
        { id: "bottom_left",  label: "Bottom-left corner",  prop: "cornerBottomLeft" },
        { id: "bottom_right", label: "Bottom-right corner", prop: "cornerBottomRight" },
        { id: "top_left",     label: "Top-left corner",     prop: "cornerTopLeft" },
        { id: "top_right",    label: "Top-right corner",    prop: "cornerTopRight" }
    ]

    function actionFor(cornerId) {
        if (cornerId === "top_left") return String(Config.cornerTopLeft || "none");
        if (cornerId === "top_right") return String(Config.cornerTopRight || "none");
        if (cornerId === "bottom_left") return String(Config.cornerBottomLeft || "none");
        if (cornerId === "bottom_right") return String(Config.cornerBottomRight || "none");
        return "none";
    }

    function setCornerAction(cornerId, actionId) {
        const a = String(actionId || "none");
        if (cornerId === "top_left") HyprSettings.setConfig("cornerTopLeft", a, "Top-left corner shortcut");
        else if (cornerId === "top_right") HyprSettings.setConfig("cornerTopRight", a, "Top-right corner shortcut");
        else if (cornerId === "bottom_left") HyprSettings.setConfig("cornerBottomLeft", a, "Bottom-left corner shortcut");
        else if (cornerId === "bottom_right") HyprSettings.setConfig("cornerBottomRight", a, "Bottom-right corner shortcut");
    }

    function actionLabel(actionId) {
        const id = String(actionId || "none");
        if (id === "none" || id === "") return "None";
        for (let i = 0; i < root.actionCatalog.length; i++) {
            if (root.actionCatalog[i].id === id) return root.actionCatalog[i].label;
        }
        return "None";
    }

    function cornerLabel(cornerId) {
        for (let i = 0; i < root.cornerDefs.length; i++) {
            if (root.cornerDefs[i].id === cornerId) return root.cornerDefs[i].label;
        }
        return "Screen corner";
    }

    function openCornerPicker(cornerId) {
        root.editingCorner = cornerId;
        root.editingCornerTitle = root.cornerLabel(cornerId);
        root.pendingCornerAction = root.actionFor(cornerId);
    }

    // =========================================================================
    // 1. HEADER + INTERACTIVE SCREEN CORNER ILLUSTRATION
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 12

        ColumnLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            spacing: 4

            Text {
                text: "Customize corner shortcuts"
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeLarge
                font.bold: true
            }

            Text {
                Layout.fillWidth: true
                text: "Choose the following areas to customize corner shortcuts. Click a corner on the display or select a row below."
                color: Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.WordWrap
            }
        }

        // Stylized Laptop / Display Preview with 4 interactive corner triangles
        Item {
            Layout.fillWidth: true
            implicitHeight: 196

            Item {
                id: laptopStage
                anchors.centerIn: parent
                width: 248
                height: 162

                // Display bezel
                Rectangle {
                    id: screenFrame
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    width: 224
                    height: 146
                    radius: Theme.shapeSmall
                    color: Theme.surfaceContainerLowest
                    border.width: 4
                    border.color: Theme.alpha(Theme.on_surface_variant, 0.72)
                    clip: true

                    // Subtle abstract wallpaper blobs (matching the Base UI illustration style)
                    Rectangle {
                        x: 16; y: -12
                        width: 68; height: 68
                        radius: Theme.windowRounding
                        color: Theme.alpha(Theme.foreground, Theme.isDark ? 0.08 : 0.06)
                    }
                    Rectangle {
                        x: 142; y: 34
                        width: 72; height: 96
                        radius: Theme.windowRounding
                        color: Theme.alpha(Theme.foreground, Theme.isDark ? 0.09 : 0.07)
                    }
                    Rectangle {
                        x: -14; y: 92
                        width: 58; height: 58
                        radius: Theme.windowRounding
                        color: Theme.alpha(Theme.foreground, Theme.isDark ? 0.07 : 0.05)
                    }

                    // Subtle dock dots along the bottom center of the preview display
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 10
                        spacing: 6
                        Repeater {
                            model: 4
                            Rectangle {
                                width: 11; height: 11; radius: Theme.windowRounding
                                color: Theme.alpha(Theme.foreground, Theme.isDark ? 0.16 : 0.14)
                            }
                        }
                    }

                    // Reusable interactive corner triangle component
                    component PreviewCorner: Item {
                        id: pc
                        required property string cornerId
                        readonly property string act: root.actionFor(cornerId)
                        readonly property bool assigned: act !== "none" && act !== ""
                        readonly property bool selected: root.editingCorner === cornerId
                        readonly property bool hovered: pcMouse.containsMouse || root.hoveredCorner === cornerId
                        readonly property color triColor: {
                            if (selected) return Theme.primary;
                            if (assigned) return Theme.alpha(Theme.primary, hovered ? 1.0 : 0.85);
                            return hovered ? Theme.alpha(Theme.primary, 0.55) : Theme.alpha(Theme.primary, 0.28);
                        }

                        width: 34
                        height: 34
                        z: 10

                        onTriColorChanged: triCanvas.requestPaint()
                        onSelectedChanged: triCanvas.requestPaint()

                        Canvas {
                            id: triCanvas
                            anchors.fill: parent
                            antialiasing: true
                            onPaint: {
                                const ctx = getContext("2d");
                                if (!ctx) return;
                                ctx.clearRect(0, 0, width, height);
                                const pad = 7;
                                const s = pc.selected ? 19 : 16;
                                ctx.fillStyle = pc.triColor;
                                ctx.beginPath();
                                if (pc.cornerId === "top_left") {
                                    ctx.moveTo(pad, pad);
                                    ctx.lineTo(pad + s, pad);
                                    ctx.lineTo(pad, pad + s);
                                } else if (pc.cornerId === "top_right") {
                                    ctx.moveTo(width - pad, pad);
                                    ctx.lineTo(width - pad - s, pad);
                                    ctx.lineTo(width - pad, pad + s);
                                } else if (pc.cornerId === "bottom_left") {
                                    ctx.moveTo(pad, height - pad);
                                    ctx.lineTo(pad + s, height - pad);
                                    ctx.lineTo(pad, height - pad - s);
                                } else {
                                    ctx.moveTo(width - pad, height - pad);
                                    ctx.lineTo(width - pad - s, height - pad);
                                    ctx.lineTo(width - pad, height - pad - s);
                                }
                                ctx.closePath();
                                ctx.fill();
                            }
                        }

                        MouseArea {
                            id: pcMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: root.hoveredCorner = pc.cornerId
                            onExited: if (root.hoveredCorner === pc.cornerId) root.hoveredCorner = ""
                            onClicked: root.openCornerPicker(pc.cornerId)
                        }
                    }

                    PreviewCorner {
                        cornerId: "top_left"
                        anchors.top: parent.top
                        anchors.left: parent.left
                    }
                    PreviewCorner {
                        cornerId: "top_right"
                        anchors.top: parent.top
                        anchors.right: parent.right
                    }
                    PreviewCorner {
                        cornerId: "bottom_left"
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left
                    }
                    PreviewCorner {
                        cornerId: "bottom_right"
                        anchors.bottom: parent.bottom
                        anchors.right: parent.right
                    }
                }

                // Laptop base bar beneath the display
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: screenFrame.bottom
                    anchors.topMargin: 2
                    width: 242
                    height: 6
                    radius: Theme.windowRounding
                    color: Theme.alpha(Theme.on_surface_variant, 0.72)
                }
            }
        }
    }

    // =========================================================================
    // 2. CORNER SHORTCUT LIST (Click row -> Radio Picker Dialog)
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: Theme.appListGap

        Repeater {
            model: root.cornerDefs

            delegate: BaseListItem {
                id: cornerItem
                required property var modelData
                required property int index

                readonly property string cid: String(modelData.id)
                readonly property string currentAction: root.actionFor(cid)
                readonly property string pos: index === 0
                    ? "first"
                    : (index === root.cornerDefs.length - 1 ? "last" : "middle")

                Layout.fillWidth: true
                position: cornerItem.pos
                showDivider: cornerItem.index < root.cornerDefs.length - 1
                interactive: true
                selected: root.editingCorner === cornerItem.cid
                headline: cornerItem.modelData.label
                supportingText: root.actionLabel(cornerItem.currentAction)
                onClicked: root.openCornerPicker(cornerItem.cid)

                BaseIcon {
                    icon: "chevron-right"
                    size: Theme.sf(15)
                    color: Theme.fg3
                }
            }
        }
    }

    // OS Radio List Dialog for selecting a corner shortcut action
    BaseDialog {
        id: cornerPickerDialog
        open: root.editingCorner.length > 0
        title: root.editingCornerTitle
        supportingText: "Choose what happens when this screen corner is triggered."
        confirmLabel: "Apply"
        cancelLabel: "Cancel"
        dialogWidth: 420
        onAccepted: {
            root.setCornerAction(root.editingCorner, root.pendingCornerAction);
            root.editingCorner = "";
        }
        onRejected: root.editingCorner = ""

        Flickable {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(340, radioCol.implicitHeight)
            contentWidth: width
            contentHeight: radioCol.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: radioCol
                width: parent.width
                spacing: 2

                Repeater {
                    model: root.actionCatalog

                    delegate: Rectangle {
                        id: optRow
                        required property var modelData
                        readonly property bool isSel: root.pendingCornerAction === String(modelData.id)
                        Layout.fillWidth: true
                        implicitHeight: 40
                        radius: Theme.controlRadius
                        color: optM.pressed
                            ? Theme.subtleBgPressed
                            : (isSel ? Theme.subtleBgSelected : (optM.containsMouse ? Theme.subtleBgHover : "transparent"))
                        Behavior on color { ColorAnimation { duration: Theme.durationUltraFast } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 6
                            anchors.rightMargin: 10
                            spacing: 8

                            BaseRadioButton {
                                checked: optRow.isSel
                                onClicked: root.pendingCornerAction = String(optRow.modelData.id)
                            }

                            BaseIcon {
                                icon: optRow.modelData.icon
                                size: Theme.sf(14)
                                color: optRow.isSel ? Theme.compoundBrandFg : Theme.fg3
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                Text {
                                    Layout.fillWidth: true
                                    text: optRow.modelData.label
                                    elide: Text.ElideRight
                                    color: optRow.isSel ? Theme.fg1 : Theme.fg2
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    font.weight: optRow.isSel ? Font.DemiBold : Font.Normal
                                }
                                Text {
                                    visible: String(optRow.modelData.desc || "").length > 0
                                    Layout.fillWidth: true
                                    text: String(optRow.modelData.desc || "")
                                    elide: Text.ElideRight
                                    color: Theme.fg3
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(10)
                                }
                            }
                        }

                        MouseArea {
                            id: optM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.pendingCornerAction = String(optRow.modelData.id)
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // 3. TRIGGER BEHAVIOR (Click vs Hover Dwell)
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            Layout.leftMargin: 4
            text: "Activation"
            color: Theme.primary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.appListGap

            BaseListItem {
                position: String(Config.cornerTriggerMode || "click") === "hover" ? "first" : "single"
                showDivider: String(Config.cornerTriggerMode || "click") === "hover"
                headline: "Trigger Method"
                supportingText: String(Config.cornerTriggerMode || "click") === "hover"
                    ? "Move the pointer into an assigned screen corner to trigger its shortcut"
                    : "Click an assigned screen corner to trigger its shortcut"
                BaseConnectedButtonGroup {
                    buttonHeight: 28
                    horizontalPadding: 12
                    showCheckIcon: false
                    currentValue: String(Config.cornerTriggerMode || "click")
                    options: [
                        { id: "click", label: "Click" },
                        { id: "hover", label: "Hover" }
                    ]
                    onSelected: (v) => HyprSettings.setConfig("cornerTriggerMode", String(v), "Corner trigger mode")
                }
            }

            BaseListItem {
                visible: String(Config.cornerTriggerMode || "click") === "hover"
                position: "last"
                headline: "Hover Dwell Delay"
                supportingText: "How long the cursor must rest in a corner before triggering"
                BaseConnectedButtonGroup {
                    buttonHeight: 28
                    horizontalPadding: 9
                    showCheckIcon: false
                    currentValue: Number(Config.cornerHoverDwellMs) || 220
                    options: [
                        { value: 120, label: "120ms" },
                        { value: 220, label: "220ms" },
                        { value: 350, label: "350ms" },
                        { value: 500, label: "500ms" }
                    ]
                    onSelected: (v) => HyprSettings.setConfig("cornerHoverDwellMs", Number(v), "Corner hover delay")
                }
            }
        }
    }
}
