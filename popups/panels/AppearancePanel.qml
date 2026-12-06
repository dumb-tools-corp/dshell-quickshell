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

    spacing: 12

    PanelHeader {
        showBack: root.showBack
        glyph: "󰏘"
        title: "Appearance"
        subtitle: Theme.isDark ? "Dark mode" : "Light mode"
        onBackClicked: root.backClicked()
    }

    Divider {}

    // ---- THEME MODE & LIVE PALETTE ----
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        SectionLabel {
            title: "THEME & PALETTE"
            detail: Theme.isDark ? "Dark" : "Light"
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

        // Live wallpaper-derived palette swatches (click any swatch to copy hex)
        RowLayout {
            Layout.fillWidth: true
            spacing: 5

            Repeater {
                model: [
                    { name: "Primary",   col: Theme.primary },
                    { name: "Secondary", col: Theme.secondary },
                    { name: "Success",   col: Theme.success },
                    { name: "Warning",   col: Theme.warning },
                    { name: "Error",     col: Theme.error },
                    { name: "Surface",   col: Theme.surface_variant }
                ]
                delegate: Rectangle {
                    id: swRect
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: 18
                    radius: Config.cornerRadius
                    color: modelData.col
                    border.width: 1
                    border.color: swM.containsMouse ? Theme.foreground : Theme.outline_variant
                    Accessible.role: Accessible.Button
                    Accessible.name: "Copy " + swRect.modelData.name + " color"

                    MouseArea {
                        id: swM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            const hex = String(swRect.modelData.col);
                            Quickshell.execDetached(["wl-copy", hex]);
                            Notify.status("Copied " + swRect.modelData.name + " (" + hex + ")");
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

    // ---- BAR & SURFACE APPEARANCE ----
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        SectionLabel {
            title: "BAR & SURFACE"
            detail: Config.barPosition === "bottom" ? "Bottom" : "Top"
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                Layout.fillWidth: true
                text: "Bar position"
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

        QsSlider {
            glyph: "󰂵"
            accessibleName: "Bar background opacity"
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

        RowLayout {
            Layout.fillWidth: true
            spacing: 4

            Text {
                Layout.fillWidth: true
                text: "Corner radius"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.foreground
            }

            Repeater {
                model: [0, 4, 8, 12]
                delegate: Rectangle {
                    id: radPill
                    required property int modelData
                    readonly property bool sel: Config.cornerRadius === modelData
                    implicitWidth: 36
                    implicitHeight: 24
                    radius: Config.cornerRadius
                    color: sel ? Theme.primary : (radM.containsMouse ? Theme.surface_variant : Theme.surface)
                    border.width: 1
                    border.color: sel ? Theme.primary : Theme.outline_variant

                    Text {
                        anchors.centerIn: parent
                        text: String(radPill.modelData)
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                        font.bold: radPill.sel
                        color: radPill.sel ? Theme.on_primary : Theme.foreground
                    }

                    MouseArea {
                        id: radM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: HyprSettings.setConfig("cornerRadius", radPill.modelData, "Corner radius")
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 4

            Text {
                Layout.fillWidth: true
                text: "Font scale"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.foreground
            }

            Repeater {
                model: [
                    { val: 0.9, label: "90%" },
                    { val: 1.0, label: "100%" },
                    { val: 1.1, label: "110%" },
                    { val: 1.2, label: "120%" }
                ]
                delegate: Rectangle {
                    id: fsPill
                    required property var modelData
                    readonly property bool sel: Math.abs(Config.fontScale - modelData.val) < 0.03
                    implicitWidth: 42
                    implicitHeight: 24
                    radius: Config.cornerRadius
                    color: sel ? Theme.primary : (fsM.containsMouse ? Theme.surface_variant : Theme.surface)
                    border.width: 1
                    border.color: sel ? Theme.primary : Theme.outline_variant

                    Text {
                        anchors.centerIn: parent
                        text: fsPill.modelData.label
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                        font.bold: fsPill.sel
                        color: fsPill.sel ? Theme.on_primary : Theme.foreground
                    }

                    MouseArea {
                        id: fsM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: HyprSettings.setConfig("fontScale", fsPill.modelData.val, "Font scale")
                    }
                }
            }
        }
    }
}
