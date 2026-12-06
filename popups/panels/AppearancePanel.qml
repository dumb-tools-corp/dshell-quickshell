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

    // ---- THEME MODE ----
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        SectionLabel {
            title: "THEME"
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
                        Notify.status("Reapplying theme…");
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

    // ---- BEHAVIOUR & BAR OPACITY ----
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 10

        SectionLabel { title: "BEHAVIOUR" }

        RowLayout {
            Layout.fillWidth: true
            Text { Layout.fillWidth: true; text: "Transparent top bar"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.foreground }
            ToggleSwitch {
                checked: Config.barTransparent
                Accessible.name: "Transparent top bar"
                onToggled: {
                    const next = !Config.barTransparent;
                    HyprSettings.setConfig("barTransparent", next, "Transparent bar");
                    if (next && Config.barOpacity >= 0.7) HyprSettings.setConfig("barOpacity", 0.0, "Bar opacity");
                    else if (!next && Config.barOpacity < 0.5) HyprSettings.setConfig("barOpacity", 1.0, "Bar opacity");
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Text { Layout.fillWidth: true; text: "Dynamic bar opacity"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.foreground }
            ToggleSwitch {
                checked: Config.barTransparent && Config.barDynamicOpacity
                interactive: Config.barTransparent
                Accessible.name: "Dynamic bar opacity"
                onToggled: if (Config.barTransparent) HyprSettings.setConfig("barDynamicOpacity", !Config.barDynamicOpacity, "Dynamic bar opacity")
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Text { Layout.fillWidth: true; text: "Auto-color folder names"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.foreground }
            ToggleSwitch {
                checked: Config.folderSmartContrast
                Accessible.name: "Auto-color folder names"
                onToggled: HyprSettings.setConfig("folderSmartContrast", !Config.folderSmartContrast, "Folder auto text color")
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Text { Layout.fillWidth: true; text: "Auto-hide bar"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.foreground }
            ToggleSwitch {
                checked: Config.autoHideBar
                Accessible.name: "Auto-hide bar"
                onToggled: HyprSettings.setConfig("autoHideBar", !Config.autoHideBar, "Auto-hide bar")
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Text { Layout.fillWidth: true; text: "Collapsible system tray"; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.foreground }
            ToggleSwitch {
                checked: Config.barZoneOf("tray") !== "" && Config.trayCollapsible
                interactive: Config.barZoneOf("tray") !== ""
                Accessible.name: "Collapsible system tray"
                onToggled: {
                    if (Config.barZoneOf("tray") !== "")
                        HyprSettings.setConfig("trayCollapsible", !Config.trayCollapsible, "Collapsible system tray");
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6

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
                    text: {
                        const pct = Math.round(Config.barOpacity * 100);
                        if (pct <= 0) return "Transparent";
                        if (pct >= 100) return "Solid";
                        return pct + "%";
                    }
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                    font.bold: true
                    color: Theme.primary
                }
            }

            // Sleek full-width inline opacity slider (updates live at 60fps; persists on release)
            Item {
                id: opTrack
                Layout.fillWidth: true
                implicitHeight: 22
                Accessible.role: Accessible.Slider
                Accessible.name: "Bar background opacity, " + Math.round(Config.barOpacity * 100) + "%"

                readonly property real norm: Math.max(0, Math.min(1, Config.barOpacity))

                function applyRatio(r, commit) {
                    const snapped = Math.round(Math.max(0.0, Math.min(1.0, r)) * 100) / 100;
                    const wantTrans = snapped < 0.99;
                    if (commit) {
                        Config.set("barOpacity", snapped);
                        if (Config.barTransparent !== wantTrans) Config.set("barTransparent", wantTrans);
                    } else {
                        Config.barOpacity = snapped;
                        if (Config.barTransparent !== wantTrans) Config.barTransparent = wantTrans;
                    }
                }

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: 6
                    radius: Config.cornerRadius
                    color: Theme.surface_variant
                    border.width: 1
                    border.color: Theme.outline_variant

                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: Math.round(parent.width * opTrack.norm)
                        radius: Config.cornerRadius
                        color: Theme.primary
                    }
                }

                Rectangle {
                    width: 12
                    height: 16
                    radius: Config.cornerRadius
                    anchors.verticalCenter: parent.verticalCenter
                    x: Math.round((opTrack.width - width) * opTrack.norm)
                    color: opMouse.pressed ? Theme.primary : Theme.foreground
                    border.width: 1
                    border.color: Theme.primary
                }

                MouseArea {
                    id: opMouse
                    anchors.fill: parent
                    preventStealing: true
                    cursorShape: Qt.PointingHandCursor
                    onPressed: (m) => opTrack.applyRatio(opTrack.width > 0 ? (m.x / opTrack.width) : 0, false)
                    onPositionChanged: (m) => {
                        if (pressed) opTrack.applyRatio(opTrack.width > 0 ? (m.x / opTrack.width) : 0, false);
                    }
                    onReleased: (m) => opTrack.applyRatio(opTrack.width > 0 ? (m.x / opTrack.width) : 0, true)
                }
            }
        }
    }
}
