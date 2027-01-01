import QtQuick
import QtQuick.Layouts
import "../popups"
import "../popups/panels"
import ".."

// GNOME Settings-inspired Mouse & Touchpad preferences pane, styled in Quickshell's theme.
// Features General (Primary Button, per-layout Window Focus: Hover / Loose / Click), Pointer Speed slider (Slow -> Fast),
// Mouse Acceleration toggle, and themed schematic Scroll Direction cards (Traditional vs Natural).
ColumnLayout {
    id: root

    property string subTab: "mouse" // "mouse" | "touchpad"
    property bool showAdvanced: false
    property string highlightedItemId: ""

    spacing: 20

    // =========================================================================
    // MOUSE TAB
    // =========================================================================
    ColumnLayout {
        visible: root.subTab === "mouse"
        Layout.fillWidth: true
        spacing: 20

        // ---- GENERAL ----
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: "General"
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: genCol.implicitHeight
                radius: Theme.appCardRadius
                color: Theme.surface
                border.width: 1
                border.color: Theme.outline_variant

                ColumnLayout {
                    id: genCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    spacing: 0

                    // Primary Button (Left | Right)
                    Item {
                        objectName: "setting-item:left_handed"
                        Layout.fillWidth: true
                        implicitHeight: 58

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            spacing: 12

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2
                                Text {
                                    text: "Primary Button"
                                    color: Theme.foreground
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    font.weight: Font.Medium
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: "Order of physical buttons on mice and touchpads"
                                    color: Theme.on_surface_variant
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(10)
                                    elide: Text.ElideRight
                                }
                            }

                            SegmentedPair {
                                options: [
                                    { id: false, label: "Left" },
                                    { id: true,  label: "Right" }
                                ]
                                currentVal: HyprSettings.leftHanded
                                onSelected: (v) => HyprSettings.setHypr("input.left_handed", !!v, "Primary Button")
                            }
                        }

                        Rectangle {
                            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                            anchors.leftMargin: 16; anchors.rightMargin: 16
                            height: 1; color: Theme.outline_variant
                        }
                    }

                    // Window focus policy per layout type (applied live by conf/focus_policy.lua)
                    Repeater {
                        model: [
                            { key: "focusTiled", itemId: "focus_tiled", title: "Focus in Tiled Layouts",
                              desc: "Dwindle, Master and Scrolling workspaces" },
                            { key: "focusFloatingTiled", itemId: "focus_floating_tiled", title: "Focus on Snapped Windows",
                              desc: "Floating layout: windows tiled/snapped into a layout" },
                            { key: "focusFloatingFree", itemId: "focus_floating_free", title: "Focus on Free Windows",
                              desc: "Floating layout: free (not tiled) floating windows" }
                        ]
                        delegate: Item {
                            id: focusRow
                            required property var modelData
                            required property int index
                            objectName: "setting-item:" + focusRow.modelData.itemId
                            Layout.fillWidth: true
                            implicitHeight: 58

                            Rectangle {
                                anchors.fill: parent
                                color: Theme.alpha(Theme.primary, 0.12)
                                visible: root.highlightedItemId === focusRow.modelData.itemId
                            }

                            Rectangle {
                                anchors.top: parent.top
                                anchors.left: parent.left; anchors.right: parent.right
                                anchors.leftMargin: 16; anchors.rightMargin: 16
                                height: 1; color: Theme.outline_variant
                                visible: focusRow.index > 0
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16
                                spacing: 12

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2
                                    Text {
                                        text: focusRow.modelData.title
                                        color: Theme.foreground
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSmall
                                        font.weight: Font.Medium
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: focusRow.modelData.desc
                                        color: Theme.on_surface_variant
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.sf(10)
                                        elide: Text.ElideRight
                                    }
                                }

                                SegmentedPair {
                                    options: [
                                        { id: "hover", label: "Hover" },
                                        { id: "loose", label: "Loose" },
                                        { id: "click", label: "Click" }
                                    ]
                                    currentVal: String(Config[focusRow.modelData.key] || "")
                                    onSelected: (v) => HyprSettings.setConfig(focusRow.modelData.key, String(v), focusRow.modelData.title)
                                }
                            }
                        }
                    }
                }
            }
        }

        // ---- MOUSE ----
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: "Mouse"
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: mouseCol.implicitHeight
                radius: Theme.appCardRadius
                color: Theme.surface
                border.width: 1
                border.color: Theme.outline_variant

                ColumnLayout {
                    id: mouseCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    spacing: 0

                    // Pointer Speed (Slow ----o---- Fast)
                    SpeedSliderRow {
                        objectName: "setting-item:sensitivity"
                        title: "Pointer Speed"
                        minVal: -1.0
                        maxVal: 1.0
                        stepVal: 0.05
                        currentVal: Number(HyprSettings.sensitivity) || 0.0
                        showDivider: true
                        onEdited: (v) => HyprSettings.setHypr("input.sensitivity", v, "Pointer Speed")
                    }

                    // Mouse Acceleration
                    Item {
                        objectName: "setting-item:accel_profile"
                        Layout.fillWidth: true
                        implicitHeight: 58

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            spacing: 12

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2
                                Text {
                                    text: "Mouse Acceleration"
                                    color: Theme.foreground
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    font.weight: Font.Medium
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: "Recommended for most users and applications"
                                    color: Theme.on_surface_variant
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(10)
                                    elide: Text.ElideRight
                                }
                            }

                            BaseSwitch {
                                readonly property bool accelOn: String(HyprSettings.accelProfile || "").toLowerCase() !== "flat"
                                checked: accelOn
                                onToggled: HyprSettings.setHypr("input.accel_profile", accelOn ? "flat" : "", "Mouse Acceleration")
                            }
                        }

                        Rectangle {
                            visible: root.showAdvanced
                            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                            anchors.leftMargin: 16; anchors.rightMargin: 16
                            height: 1; color: Theme.outline_variant
                        }
                    }

                    // Wheel Scroll Speed (Advanced)
                    SpeedSliderRow {
                        visible: root.showAdvanced
                        title: "Wheel Scroll Speed"
                        minVal: 0.4
                        maxVal: 2.4
                        stepVal: 0.1
                        currentVal: Number(HyprSettings.scrollFactor) || 1.0
                        showDivider: false
                        onEdited: (v) => HyprSettings.setHypr("input.scroll_factor", v, "Mouse Scroll Speed")
                    }
                }
            }
        }

        // ---- MOUSE SCROLL DIRECTION ----
        ScrollDirectionSection {
            objectName: "setting-item:mouse_natural_scroll"
            isTouchpad: false
            naturalEnabled: HyprSettings.mouseNaturalScroll
            onNaturalSelected: (nat) => HyprSettings.setHypr("input.natural_scroll", nat, "Mouse Scroll Direction")
        }

        // ---- CURSOR THEME & THEME COLORS ----
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: "Cursor Theme & Colors"
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
            }

            CursorThemePicker {
                Layout.fillWidth: true
            }
        }
    }

    // =========================================================================
    // TOUCHPAD TAB
    // =========================================================================
    ColumnLayout {
        visible: root.subTab === "touchpad"
        Layout.fillWidth: true
        spacing: 20

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: "Touchpad"
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: tpCol.implicitHeight
                radius: Theme.appCardRadius
                color: Theme.surface
                border.width: 1
                border.color: Theme.outline_variant

                ColumnLayout {
                    id: tpCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    spacing: 0

                    // Tap to Click
                    Item {
                        objectName: "setting-item:tap_to_click"
                        Layout.fillWidth: true
                        implicitHeight: 58

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            spacing: 12

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2
                                Text {
                                    text: "Tap to Click"
                                    color: Theme.foreground
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    font.weight: Font.Medium
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: "Single finger tap registers as a primary click"
                                    color: Theme.on_surface_variant
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(10)
                                    elide: Text.ElideRight
                                }
                            }

                            BaseSwitch {
                                checked: HyprSettings.tapToClick
                                onToggled: HyprSettings.setHypr("input.touchpad.tap_to_click", !HyprSettings.tapToClick, "Tap to Click")
                            }
                        }

                        Rectangle {
                            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                            anchors.leftMargin: 16; anchors.rightMargin: 16
                            height: 1; color: Theme.outline_variant
                        }
                    }

                    // Disable While Typing
                    Item {
                        objectName: "setting-item:dwt"
                        Layout.fillWidth: true
                        implicitHeight: 58

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            spacing: 12

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2
                                Text {
                                    text: "Disable While Typing"
                                    color: Theme.foreground
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    font.weight: Font.Medium
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: "Reject accidental palm contacts while typing"
                                    color: Theme.on_surface_variant
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(10)
                                    elide: Text.ElideRight
                                }
                            }

                            BaseSwitch {
                                checked: HyprSettings.disableWhileTyping
                                onToggled: HyprSettings.setHypr("input.touchpad.disable_while_typing", !HyprSettings.disableWhileTyping, "Disable While Typing")
                            }
                        }

                        Rectangle {
                            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                            anchors.leftMargin: 16; anchors.rightMargin: 16
                            height: 1; color: Theme.outline_variant
                        }
                    }

                    // Touchpad Scroll Speed
                    SpeedSliderRow {
                        objectName: "setting-item:tp_scroll"
                        title: "Two-Finger Scroll Speed"
                        minVal: 0.4
                        maxVal: 2.4
                        stepVal: 0.1
                        currentVal: Number(HyprSettings.touchpadScrollFactor) || 1.0
                        showDivider: root.showAdvanced
                        onEdited: (v) => HyprSettings.setHypr("input.touchpad.scroll_factor", v, "Touchpad Scroll Speed")
                    }

                    // Drag Lock (Advanced)
                    Item {
                        objectName: "setting-item:drag_lock"
                        visible: root.showAdvanced
                        Layout.fillWidth: true
                        implicitHeight: 58

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            spacing: 12

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2
                                Text {
                                    text: "Drag Lock"
                                    color: Theme.foreground
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    font.weight: Font.Medium
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: "Keep dragging briefly when lifting your finger to reposition"
                                    color: Theme.on_surface_variant
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(10)
                                    elide: Text.ElideRight
                                }
                            }

                            BaseSwitch {
                                checked: HyprSettings.dragLock
                                onToggled: HyprSettings.setHypr("input.touchpad.drag_lock", !HyprSettings.dragLock, "Drag Lock")
                            }
                        }
                    }
                }
            }
        }

        // ---- TOUCHPAD SCROLL DIRECTION ----
        ScrollDirectionSection {
            objectName: "setting-item:natural_scroll"
            isTouchpad: true
            naturalEnabled: HyprSettings.naturalScroll
            onNaturalSelected: (nat) => HyprSettings.setHypr("input.touchpad.natural_scroll", nat, "Touchpad Scroll Direction")
        }

        // ---- MULTITASKING GESTURES ----
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: "Multitasking Gestures"
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: gestCol.implicitHeight
                radius: Theme.appCardRadius
                color: Theme.surface
                border.width: 1
                border.color: Theme.outline_variant

                ColumnLayout {
                    id: gestCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    spacing: 0

                    Repeater {
                        model: [
                            { title: "Switch Workspaces",           detail: "3-finger swipe left or right" },
                            { title: "Mission Control Overview",    detail: "3-finger swipe up" },
                            { title: "Move Window to Workspace",    detail: "4-finger swipe left or right" }
                        ]
                        delegate: Item {
                            id: gRow
                            required property var modelData
                            required property int index
                            Layout.fillWidth: true
                            implicitHeight: 46

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16
                                spacing: 12

                                Text {
                                    Layout.fillWidth: true
                                    text: gRow.modelData.title
                                    color: Theme.foreground
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    font.weight: Font.Medium
                                }

                                Text {
                                    text: gRow.modelData.detail
                                    color: Theme.on_surface_variant
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(10)
                                }
                            }

                            Rectangle {
                                visible: gRow.index < 2
                                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                                anchors.leftMargin: 16; anchors.rightMargin: 16
                                height: 1; color: Theme.outline_variant
                            }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // REUSABLE COMPONENTS
    // =========================================================================
    component SegmentedPair: BaseConnectedButtonGroup {
        property var currentVal: null
        currentValue: currentVal
        buttonHeight: 30
        horizontalPadding: 12
        showCheckIcon: false
    }

    component SpeedSliderRow: Item {
        id: ssr
        property string title: ""
        property real minVal: -1.0
        property real maxVal: 1.0
        property real stepVal: 0.05
        property real currentVal: 0.0
        property bool showDivider: false
        signal edited(real val)

        readonly property real ratio: Math.max(0.0, Math.min(1.0, (currentVal - minVal) / Math.max(0.0001, maxVal - minVal)))

        Layout.fillWidth: true
        implicitHeight: 64

        function applyAt(mx) {
            const r = Math.max(0.0, Math.min(1.0, mx / Math.max(1, track.width)));
            const raw = ssr.minVal + r * (ssr.maxVal - ssr.minVal);
            const snapped = Math.round(raw / ssr.stepVal) * ssr.stepVal;
            const clamped = Math.max(ssr.minVal, Math.min(ssr.maxVal, Math.round(snapped * 100) / 100));
            ssr.edited(clamped);
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            spacing: 16

            Text {
                Layout.preferredWidth: 160
                text: ssr.title
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.weight: Font.Medium
                elide: Text.ElideRight
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 5

                BaseSlider {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 28
                    value: ssr.currentVal
                    minValue: ssr.minVal
                    maxValue: ssr.maxVal
                    stepSize: ssr.stepVal
                    nominalTick: 0.5
                    showValueBubble: true
                    valueLabel: Number(ssr.currentVal).toFixed(2)
                    accessibleName: ssr.title
                    onMoved: (v) => ssr.edited(Math.round(v * 100) / 100)
                }

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: "Slow"
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(9)
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: "Fast"
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(9)
                    }
                }
            }
        }

        Rectangle {
            visible: ssr.showDivider
            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
            anchors.leftMargin: 16; anchors.rightMargin: 16
            height: 1; color: Theme.outline_variant
        }
    }

    // Themed GNOME-inspired Scroll Direction cards with mini-window + mouse/trackpad schematic
    component ScrollDirectionSection: Rectangle {
        id: sds
        property bool isTouchpad: false
        property bool naturalEnabled: false
        signal naturalSelected(bool natural)

        Layout.fillWidth: true
        implicitHeight: sdsCol.implicitHeight + 32
        radius: Theme.appCardRadius
        color: Theme.surface
        border.width: 1
        border.color: Theme.outline_variant

        ColumnLayout {
            id: sdsCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            spacing: 12

            Text {
                text: "Scroll Direction"
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.weight: Font.Medium
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                ScrollSchematicCard {
                    Layout.fillWidth: true
                    title: "Traditional"
                    subtitle: "Scrolling moves the view"
                    isTouchpad: sds.isTouchpad
                    isNatural: false
                    selected: !sds.naturalEnabled
                    onClicked: sds.naturalSelected(false)
                }

                ScrollSchematicCard {
                    Layout.fillWidth: true
                    title: "Natural"
                    subtitle: "Scrolling moves the content"
                    isTouchpad: sds.isTouchpad
                    isNatural: true
                    selected: sds.naturalEnabled
                    onClicked: sds.naturalSelected(true)
                }
            }
        }
    }

    component ScrollSchematicCard: ColumnLayout {
        id: card
        property string title: ""
        property string subtitle: ""
        property bool isTouchpad: false
        property bool isNatural: false
        property bool selected: false
        signal clicked()

        spacing: 10

        // Illustrated preview box
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 148
            radius: Theme.appCardRadius
            color: card.selected ? Theme.alpha(Theme.primaryContainer, 0.45) : (cardM.containsMouse ? Theme.surfaceContainerHigh : Theme.surfaceContainerLow)
            border.width: card.selected ? 2 : 1
            border.color: card.selected ? Theme.primary : Theme.outline_variant

            Row {
                anchors.centerIn: parent
                spacing: 18

                // Mini desktop window illustration
                Rectangle {
                    width: 86
                    height: 86
                    radius: Theme.shapeExtraSmall
                    color: Theme.background
                    border.width: 2
                    border.color: card.selected ? Theme.primary : Theme.outline

                    // Mini window titlebar
                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        height: 14
                        color: card.selected ? Theme.alpha(Theme.primary, 0.22) : Theme.surfaceContainerHigh

                        Text {
                            anchors.right: parent.right
                            anchors.rightMargin: 4
                            anchors.verticalCenter: parent.verticalCenter
                            text: "×"
                            color: card.selected ? Theme.primary : Theme.on_surface_variant
                            font.family: Theme.fontFamily
                            font.pixelSize: 9
                            font.bold: true
                        }
                    }

                    // Mini 3x2 content tiles + scroll direction chevron
                    Grid {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.topMargin: 20
                        anchors.leftMargin: 6
                        anchors.rightMargin: 6
                        anchors.bottomMargin: 6
                        columns: 3
                        spacing: 4

                        Repeater {
                            model: 6
                            delegate: Rectangle {
                                required property int index
                                width: 22
                                height: 26
                                color: {
                                    const centerTile = (!card.isNatural && index === 4) || (card.isNatural && index === 1);
                                    if (centerTile) return "transparent";
                                    return card.selected ? Theme.primary : Theme.alpha(Theme.on_surface_variant, 0.55);
                                }

                                BaseIcon {
                                    visible: (!card.isNatural && parent.index === 4) || (card.isNatural && parent.index === 1)
                                    anchors.centerIn: parent
                                    icon: "chevrons-up"
                                    size: 16
                                    color: card.selected ? Theme.primary : Theme.on_surface_variant
                                }
                            }
                        }
                    }
                }

                // Mouse or Touchpad schematic with wheel/finger direction arrow
                Item {
                    width: 48
                    height: 86

                    // Mouse body
                    Rectangle {
                        visible: !card.isTouchpad
                        anchors.fill: parent
                        radius: Theme.windowRounding
                        color: Theme.background
                        border.width: 2
                        border.color: card.selected ? Theme.primary : Theme.outline

                        // Button split line
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 4
                            width: 1.5
                            height: 28
                            color: card.selected ? Theme.primary : Theme.outline
                        }
                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 4
                            anchors.rightMargin: 4
                            y: 32
                            height: 1.5
                            color: card.selected ? Theme.alpha(Theme.primary, 0.45) : Theme.outline_variant
                        }

                        // Scroll wheel pill
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 12
                            width: 10
                            height: 18
                            radius: Theme.windowRounding
                            color: card.selected ? Theme.primaryContainer : Theme.surfaceContainerHigh
                            border.width: 1.5
                            border.color: card.selected ? Theme.primary : Theme.on_surface_variant
                        }

                        // Scroll motion arrow (down for Traditional, up for Natural)
                        BaseIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: card.isNatural ? 0 : 28
                            icon: card.isNatural ? "arrow-up" : "arrow-down"
                            size: 16
                            color: card.selected ? Theme.primary : Theme.on_surface_variant
                        }
                    }

                    // Touchpad body
                    Rectangle {
                        visible: card.isTouchpad
                        anchors.centerIn: parent
                        width: 54
                        height: 68
                        radius: Theme.appControlRadius
                        color: Theme.background
                        border.width: 2
                        border.color: card.selected ? Theme.primary : Theme.outline

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 14
                            height: 1
                            color: Theme.outline_variant
                        }

                        Row {
                            anchors.centerIn: parent
                            anchors.verticalCenterOffset: -4
                            spacing: 4
                            BaseIcon {
                                icon: card.isNatural ? "arrow-up" : "arrow-down"
                                size: 16
                                color: card.selected ? Theme.primary : Theme.on_surface_variant
                            }
                            BaseIcon {
                                icon: card.isNatural ? "arrow-up" : "arrow-down"
                                size: 16
                                color: card.selected ? Theme.primary : Theme.on_surface_variant
                            }
                        }
                    }
                }
            }

            MouseArea {
                id: cardM
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: card.clicked()
            }
        }

        // Radio indicator + label row below preview box
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            BaseRadioButton {
                checked: card.selected
                onClicked: card.clicked()
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    text: card.title
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: card.selected
                }

                Text {
                    Layout.fillWidth: true
                    text: card.subtitle
                    color: Theme.on_surface_variant
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.sf(10)
                    elide: Text.ElideRight
                }
            }
        }

        TapHandler {
            onTapped: card.clicked()
        }
    }
}
