import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Shared Appearance panel (hosted both in standalone AppearancePopup and Control Center SettingsPopup).
ColumnLayout {
    id: root

    property bool showBack: false
    property bool active: false
    signal backClicked()
    signal requestDismiss()

    readonly property var themePresets: [
        { id: "vercel-black", label: "Vercel",     dot: "#ededed" },
        { id: "nord",         label: "Nord",       dot: "#88c0d0" },
        { id: "catppuccin",   label: "Catppuccin", dot: "#cba6f7" },
        { id: "tokyo-night",  label: "Tokyo",      dot: "#7aa2f7" },
        { id: "gruvbox",      label: "Gruvbox",    dot: "#fabd2f" },
        { id: "rose-pine",    label: "Rosé Pine",  dot: "#ebbcba" },
        { id: "dracula",      label: "Dracula",    dot: "#bd93f9" },
        { id: "kanagawa",     label: "Kanagawa",   dot: "#7e9cd8" },
        { id: "everforest",   label: "Everforest", dot: "#a7c080" },
        { id: "one-dark",     label: "One Dark",   dot: "#61afef" }
    ]

    function stepConfigInt(key, delta, minVal, maxVal, label) {
        const cur = Number(Config[key]) || 0;
        const next = Math.max(minVal, Math.min(maxVal, cur + delta));
        if (next !== cur) HyprSettings.setConfig(key, next, label);
    }

    spacing: 12

    PanelHeader {
        showBack: root.showBack
        glyph: "󰏘"
        title: "Appearance"
        subtitle: (Theme.isDark ? "Dark" : "Light") + " · " + Theme.inspiration
        onBackClicked: root.backClicked()
    }

    Divider {}

    // ---- THEME MODE & DTHEME INSPIRATION PALETTES ----
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        SectionLabel {
            title: "THEME & PALETTE"
            detail: Theme.inspiration
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Repeater {
                model: [
                    { id: "dark",  label: "Dark",  glyph: "󰖔" },
                    { id: "light", label: "Light", glyph: "󰖙" }
                ]
                delegate: Rectangle {
                    id: modePill
                    required property var modelData
                    readonly property bool sel: (modelData.id === "dark") === Theme.isDark
                    Layout.fillWidth: true
                    implicitHeight: 30
                    radius: Config.cornerRadius
                    color: sel ? Theme.primary : (modeM.containsMouse ? Theme.surface_variant : Theme.surface)
                    border.width: 1
                    border.color: sel ? Theme.primary : Theme.outline_variant
                    Accessible.role: Accessible.Button
                    Accessible.name: modePill.modelData.label + " theme"

                    Row {
                        anchors.centerIn: parent
                        spacing: 6
                        Text {
                            text: modePill.modelData.glyph
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize
                            color: modePill.sel ? Theme.on_primary : Theme.primary
                        }
                        Text {
                            text: modePill.modelData.label
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.bold: modePill.sel
                            color: modePill.sel ? Theme.on_primary : Theme.foreground
                        }
                    }

                    MouseArea {
                        id: modeM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!modePill.sel) Theme.setMode(modePill.modelData.id);
                        }
                    }
                }
            }

            Rectangle {
                implicitWidth: 32
                implicitHeight: 30
                radius: Config.cornerRadius
                color: reapM.containsMouse ? Theme.surface_variant : Theme.surface
                border.width: 1
                border.color: Theme.outline_variant
                Accessible.role: Accessible.Button
                Accessible.name: "Reapply wallpaper palette"

                Text {
                    anchors.centerIn: parent
                    text: "󰑐"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                    color: Theme.foreground
                }

                MouseArea {
                    id: reapM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        Theme.reapply();
                        Notify.status("Reapplying theme palette…");
                    }
                }
            }
        }

        // Clickable dtheme inspiration preset pills
        Flow {
            Layout.fillWidth: true
            spacing: 5

            Repeater {
                model: root.themePresets
                delegate: Rectangle {
                    id: presetPill
                    required property var modelData
                    readonly property bool sel: Theme.inspiration === modelData.id
                    width: presetRow.implicitWidth + 14
                    height: 24
                    radius: Config.cornerRadius
                    color: sel ? Theme.primary : (preM.containsMouse ? Theme.surface_variant : Theme.surface)
                    border.width: 1
                    border.color: sel ? Theme.primary : Theme.outline_variant
                    Accessible.role: Accessible.Button
                    Accessible.name: "Switch palette to " + presetPill.modelData.label

                    Row {
                        id: presetRow
                        anchors.centerIn: parent
                        spacing: 5
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 8
                            height: 8
                            radius: 4
                            color: presetPill.modelData.dot
                            border.width: 1
                            border.color: presetPill.sel ? Theme.on_primary : Theme.outline_variant
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: presetPill.modelData.label
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                            font.bold: presetPill.sel
                            color: presetPill.sel ? Theme.on_primary : Theme.foreground
                        }
                    }

                    MouseArea {
                        id: preM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!presetPill.sel) {
                                Theme.setPreset(presetPill.modelData.id);
                                Notify.status("Theme palette: " + presetPill.modelData.label);
                            }
                        }
                    }
                }
            }
        }
    }

    Divider {}

    // ---- WALLPAPER ACTIONS & SLIDESHOW ----
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        SectionLabel {
            title: "WALLPAPER"
            detail: Config.wallpaperSlideshowMinutes > 0 ? ("Every " + Config.wallpaperSlideshowMinutes + "m") : "Static"
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 30
                radius: Config.cornerRadius
                color: pickWpM.containsMouse ? Theme.primary : Theme.surface_variant
                border.width: 1
                border.color: pickWpM.containsMouse ? Theme.primary : Theme.outline_variant
                Accessible.role: Accessible.Button
                Accessible.name: "Open wallpaper picker"

                Row {
                    anchors.centerIn: parent
                    spacing: 6
                    Text {
                        text: "󰸉"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize
                        color: pickWpM.containsMouse ? Theme.on_primary : Theme.primary
                    }
                    Text {
                        text: "Pick Wallpaper"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.bold: true
                        color: pickWpM.containsMouse ? Theme.on_primary : Theme.foreground
                    }
                }

                MouseArea {
                    id: pickWpM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.requestDismiss();
                        Quickshell.execDetached(["quickshell", "ipc", "call", "wallpaper", "open"]);
                    }
                }
            }

            Rectangle {
                Layout.preferredWidth: 96
                implicitHeight: 30
                radius: Config.cornerRadius
                color: randWpM.containsMouse ? Theme.primary : Theme.surface
                border.width: 1
                border.color: randWpM.containsMouse ? Theme.primary : Theme.outline_variant
                Accessible.role: Accessible.Button
                Accessible.name: "Apply random wallpaper"

                Row {
                    anchors.centerIn: parent
                    spacing: 5
                    Text {
                        text: "󰒟"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize
                        color: randWpM.containsMouse ? Theme.on_primary : Theme.primary
                    }
                    Text {
                        text: "Random"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        color: randWpM.containsMouse ? Theme.on_primary : Theme.foreground
                    }
                }

                MouseArea {
                    id: randWpM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Quickshell.execDetached(["quickshell", "ipc", "call", "wallpaper", "random"])
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 4

            Text {
                Layout.fillWidth: true
                text: "Slideshow"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.on_surface_variant
            }

            Repeater {
                model: [
                    { mins: 0,  label: "Off" },
                    { mins: 15, label: "15m" },
                    { mins: 30, label: "30m" },
                    { mins: 60, label: "1h" }
                ]
                delegate: Rectangle {
                    id: ssPill
                    required property var modelData
                    readonly property bool sel: Number(Config.wallpaperSlideshowMinutes) === modelData.mins
                    implicitWidth: 38
                    implicitHeight: 24
                    radius: Config.cornerRadius
                    color: sel ? Theme.primary : (ssM.containsMouse ? Theme.surface_variant : Theme.surface)
                    border.width: 1
                    border.color: sel ? Theme.primary : Theme.outline_variant

                    Text {
                        anchors.centerIn: parent
                        text: ssPill.modelData.label
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                        font.bold: ssPill.sel
                        color: ssPill.sel ? Theme.on_primary : Theme.foreground
                    }

                    MouseArea {
                        id: ssM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Config.set("wallpaperSlideshowMinutes", ssPill.modelData.mins)
                    }
                }
            }
        }
    }

    Divider {}

    // ---- BAR GEOMETRY & OPACITY ----
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            SectionLabel {
                Layout.fillWidth: true
                title: "BAR GEOMETRY & OPACITY"
            }
            Text {
                text: "Reset"
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(9, Math.round(9 * Config.fontScale))
                color: rstBarM.containsMouse ? Theme.primary : Theme.on_surface_variant
                MouseArea {
                    id: rstBarM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        Config.set("barHeight", 22);
                        Config.set("barMargin", 0);
                        Config.set("barMarginLeft", 0);
                        Config.set("barMarginRight", 0);
                        Notify.status("Bar geometry reset");
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                Layout.fillWidth: true
                text: "Position"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.foreground
            }

            Repeater {
                model: [
                    { id: "top",    label: "Top" },
                    { id: "bottom", label: "Bottom" }
                ]
                delegate: Rectangle {
                    id: posPill
                    required property var modelData
                    readonly property bool sel: Config.barPosition === modelData.id
                    implicitWidth: 58
                    implicitHeight: 24
                    radius: Config.cornerRadius
                    color: sel ? Theme.primary : (posM.containsMouse ? Theme.surface_variant : Theme.surface)
                    border.width: 1
                    border.color: sel ? Theme.primary : Theme.outline_variant

                    Text {
                        anchors.centerIn: parent
                        text: posPill.modelData.label
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                        font.bold: posPill.sel
                        color: posPill.sel ? Theme.on_primary : Theme.foreground
                    }

                    MouseArea {
                        id: posM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!posPill.sel) HyprSettings.setConfig("barPosition", posPill.modelData.id, "Bar position");
                        }
                    }
                }
            }
        }

        // Labeled bar background opacity slider
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 3

            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    text: "Bar opacity"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.foreground
                }
                Text {
                    text: Math.round(Config.barOpacity * 100) + "%"
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                    color: Theme.on_surface_variant
                }
            }

            QsSlider {
                glyph: "󰂵"
                accessibleName: "Bar background opacity"
                showPercent: false
                value: Config.barOpacity
                maxValue: 1.0
                keyStep: 0.05
                onMoved: (v) => {
                    const clamped = Math.round(Math.max(0.0, Math.min(1.0, v)) * 20) / 20;
                    Config.set("barOpacity", clamped);
                    if (clamped < 0.99 && !Config.barTransparent) Config.set("barTransparent", true);
                    else if (clamped >= 0.99 && Config.barTransparent) Config.set("barTransparent", false);
                }
                onGlyphClicked: {
                    const next = !Config.barTransparent;
                    HyprSettings.setConfig("barTransparent", next, "Transparent bar");
                    if (next && Config.barOpacity >= 0.7) Config.set("barOpacity", 0.0);
                    else if (!next && Config.barOpacity < 0.5) Config.set("barOpacity", 1.0);
                }
            }
        }

        // Bar Height, Edge Offset (Top/Bottom), Left Inset, Right Inset steppers
        Repeater {
            model: [
                { key: "barHeight",      label: "Bar height",                                            val: Config.barHeight,      step: 2, min: 18, max: 48  },
                { key: "barMargin",      label: Config.barPosition === "bottom" ? "Bottom offset" : "Top offset", val: Config.barMargin,      step: 2, min: 0,  max: 40  },
                { key: "barMarginLeft",  label: "Left inset",                                            val: Config.barMarginLeft,  step: 4, min: 0,  max: 320 },
                { key: "barMarginRight", label: "Right inset",                                           val: Config.barMarginRight, step: 4, min: 0,  max: 320 }
            ]
            delegate: RowLayout {
                id: stepRow
                required property var modelData
                Layout.fillWidth: true
                spacing: 6

                Text {
                    Layout.fillWidth: true
                    text: stepRow.modelData.label
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.foreground
                }

                Rectangle {
                    implicitWidth: 24
                    implicitHeight: 24
                    radius: Config.cornerRadius
                    color: minusM.containsMouse ? Theme.surface_variant : Theme.surface
                    border.width: 1
                    border.color: Theme.outline_variant
                    Text {
                        anchors.centerIn: parent
                        text: "−"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize
                        color: Theme.foreground
                    }
                    MouseArea {
                        id: minusM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.stepConfigInt(
                            stepRow.modelData.key,
                            -stepRow.modelData.step,
                            stepRow.modelData.min,
                            stepRow.modelData.max,
                            stepRow.modelData.label
                        )
                    }
                }

                Text {
                    Layout.preferredWidth: 44
                    horizontalAlignment: Text.AlignHCenter
                    text: stepRow.modelData.val + " px"
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                    font.bold: true
                    color: Theme.foreground
                }

                Rectangle {
                    implicitWidth: 24
                    implicitHeight: 24
                    radius: Config.cornerRadius
                    color: plusM.containsMouse ? Theme.surface_variant : Theme.surface
                    border.width: 1
                    border.color: Theme.outline_variant
                    Text {
                        anchors.centerIn: parent
                        text: "+"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize
                        color: Theme.foreground
                    }
                    MouseArea {
                        id: plusM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.stepConfigInt(
                            stepRow.modelData.key,
                            stepRow.modelData.step,
                            stepRow.modelData.min,
                            stepRow.modelData.max,
                            stepRow.modelData.label
                        )
                    }
                }
            }
        }
    }
}
