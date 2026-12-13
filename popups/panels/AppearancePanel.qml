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

    readonly property bool dynamicOpacityLocked: Config.barTransparent && Config.barDynamicOpacity
    readonly property real displayedBarOpacity: dynamicOpacityLocked
        ? Number((Theme.barSmartState && Theme.barSmartState.dynamicOpacity !== undefined)
            ? Theme.barSmartState.dynamicOpacity
            : Config.barOpacity)
        : Config.barOpacity

    spacing: 12

    PanelHeader {
        showBack: root.showBack
        glyph: "󰏘"
        title: "Appearance"
        onBackClicked: root.backClicked()
    }

    Divider {}

    // ---- THEME MODE & STYLE ----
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
                    text: Theme.icon("󰑐")
                    font.family: Theme.iconFontFor("󰑐")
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

        SectionCard {
            SettingRow {
                label: "UI Style"
                type: "choice"
                value: Config.uiStyle
                choices: [
                    { val: "brutalist",  label: "Brutalist" },
                    { val: "subtle",     label: "Subtle" },
                    { val: "expressive", label: "M3" }
                ]
                onChangedTo: (v) => {
                    const r = v === "brutalist" ? 0 : (v === "subtle" ? 6 : 16);
                    HyprSettings.setConfig("uiStyle", v, "UI style");
                    HyprSettings.setConfig("cornerRadius", r, "Corner radius");
                    HyprSettings.setHypr("decoration.rounding", r, "Window rounding");
                }
            }

            Divider { subtle: true }

            SettingRow {
                label: "Match theme wallpaper"
                type: "bool"
                value: Config.themeMatchWallpaper
                onChangedTo: (v) => HyprSettings.setConfig("themeMatchWallpaper", v, "Match wallpaper to theme")
            }

            Divider { subtle: true }

            SettingRow {
                label: "Auto day/night schedule"
                hint: "Light at " + Config.dayThemeHour + ":00 · Dark at " + Config.nightThemeHour + ":00"
                type: "bool"
                value: Config.autoThemeSchedule
                onChangedTo: (v) => HyprSettings.setConfig("autoThemeSchedule", v, "Auto day/night schedule")
            }
        }
    }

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
                        text: Theme.icon("󰸉")
                        font.family: Theme.iconFontFor("󰸉")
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
                        text: Theme.icon("󰒟")
                        font.family: Theme.iconFontFor("󰒟")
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

        SectionCard {
            SettingRow {
                label: "Slideshow"
                type: "choice"
                value: Number(Config.wallpaperSlideshowMinutes)
                choices: [
                    { val: 0,  label: "Off" },
                    { val: 15, label: "15m" },
                    { val: 30, label: "30m" },
                    { val: 60, label: "1h" }
                ]
                onChangedTo: (v) => Config.set("wallpaperSlideshowMinutes", v)
            }

            Divider { subtle: true; visible: Number(Config.wallpaperSlideshowMinutes) > 0 }

            SettingRow {
                visible: Number(Config.wallpaperSlideshowMinutes) > 0
                label: "Pause slideshow on battery"
                type: "bool"
                value: Config.wallpaperSlideshowPauseBattery
                onChangedTo: (v) => Config.set("wallpaperSlideshowPauseBattery", v)
            }
        }
    }

    // ---- BAR & BEHAVIOUR ----
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        SectionLabel { title: "BAR & BEHAVIOUR" }

        SectionCard {
            SettingRow {
                label: "Bar style"
                type: "choice"
                value: Config.barStyle
                choices: [
                    { val: "classic", label: "Classic" },
                    { val: "minimal", label: "Minimal" },
                    { val: "sidebar", label: "Sidebar" }
                ]
                onChangedTo: (v) => HyprSettings.setConfig("barStyle", v, "Bar style")
            }

            Divider { subtle: true }

            SettingRow {
                label: Config.barStyle === "sidebar" ? "Sidebar edge" : "Bar position"
                type: "choice"
                value: Config.barStyle === "sidebar" ? Config.sidebarPosition : Config.barPosition
                choices: Config.barStyle === "sidebar"
                    ? [ { val: "left", label: "Left" }, { val: "right", label: "Right" } ]
                    : [ { val: "top", label: "Top" }, { val: "bottom", label: "Bottom" } ]
                onChangedTo: (v) => {
                    if (Config.barStyle === "sidebar") HyprSettings.setConfig("sidebarPosition", v, "Sidebar edge");
                    else HyprSettings.setConfig("barPosition", v, "Bar position");
                }
            }

            Divider { subtle: true }

            SettingRow {
                label: "Transparent bar"
                type: "bool"
                value: Config.barTransparent
                onChangedTo: (next) => {
                    HyprSettings.setConfig("barTransparent", next, "Transparent bar");
                    if (next && Config.barOpacity >= 0.7) HyprSettings.setConfig("barOpacity", 0.0, "Bar opacity");
                    else if (!next && Config.barOpacity < 0.99) HyprSettings.setConfig("barOpacity", 1.0, "Bar opacity");
                }
            }

            Divider { subtle: true }

            SettingRow {
                label: "Dynamic bar opacity"
                type: "bool"
                enabled: Config.barTransparent
                value: Config.barTransparent && Config.barDynamicOpacity
                onChangedTo: (v) => {
                    if (Config.barTransparent) HyprSettings.setConfig("barDynamicOpacity", v, "Dynamic bar opacity");
                }
            }

            Divider { subtle: true }

            RowLayout {
                Layout.fillWidth: true
                spacing: 4

                Text {
                    Layout.fillWidth: true
                    text: "Bar opacity"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    color: root.dynamicOpacityLocked ? Theme.on_surface_variant : Theme.foreground
                }

                Repeater {
                    model: [
                        { val: 0.0,  min: -1.0,  max: 0.175, label: "0%" },
                        { val: 0.35, min: 0.175, max: 0.525, label: "35%" },
                        { val: 0.7,  min: 0.525, max: 0.85,  label: "70%" },
                        { val: 1.0,  min: 0.85,  max: 2.0,   label: "100%" }
                    ]
                    delegate: Rectangle {
                        id: opPill
                        required property var modelData
                        readonly property bool sel: root.displayedBarOpacity >= modelData.min && root.displayedBarOpacity < modelData.max
                        implicitWidth: Math.max(38, opLbl.implicitWidth + 10)
                        implicitHeight: 24
                        radius: Config.cornerRadius
                        opacity: root.dynamicOpacityLocked ? (sel ? 0.85 : 0.45) : 1.0
                        color: root.dynamicOpacityLocked
                            ? (sel ? Theme.surface_variant : Theme.surface)
                            : (sel ? Theme.primary : (opM.containsMouse ? Theme.surface_variant : Theme.surface))
                        border.width: 1
                        border.color: root.dynamicOpacityLocked
                            ? (sel ? Theme.on_surface_variant : Theme.outline_variant)
                            : (sel ? Theme.primary : Theme.outline_variant)
                        Accessible.role: Accessible.Button
                        Accessible.name: "Bar opacity " + opPill.modelData.label + (root.dynamicOpacityLocked ? " (controlled by dynamic opacity)" : "")

                        Behavior on color { ColorAnimation { duration: 120 } }
                        Behavior on opacity { NumberAnimation { duration: 120 } }

                        Text {
                            id: opLbl
                            anchors.centerIn: parent
                            text: opPill.modelData.label
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
                            font.bold: opPill.sel
                            color: root.dynamicOpacityLocked
                                ? (opPill.sel ? Theme.foreground : Theme.on_surface_variant)
                                : (opPill.sel ? Theme.on_primary : Theme.foreground)
                        }

                        MouseArea {
                            id: opM
                            anchors.fill: parent
                            enabled: !root.dynamicOpacityLocked
                            hoverEnabled: !root.dynamicOpacityLocked
                            cursorShape: root.dynamicOpacityLocked ? Qt.ArrowCursor : Qt.PointingHandCursor
                            onClicked: {
                                const v = opPill.modelData.val;
                                const wantTrans = v < 0.99;
                                Config.set("barOpacity", v);
                                if (Config.barTransparent !== wantTrans) Config.set("barTransparent", wantTrans);
                            }
                        }
                    }
                }
            }

            Divider { subtle: true }

            SettingRow {
                label: "Auto-hide bar"
                type: "bool"
                value: Config.autoHideBar
                onChangedTo: (v) => HyprSettings.setConfig("autoHideBar", v, "Auto-hide bar")
            }

            Divider { subtle: true }

            SettingRow {
                label: "Collapsible system tray"
                type: "bool"
                enabled: Config.barZoneOf("tray") !== ""
                value: Config.barZoneOf("tray") !== "" && Config.trayCollapsible
                onChangedTo: (v) => {
                    if (Config.barZoneOf("tray") !== "")
                        HyprSettings.setConfig("trayCollapsible", v, "Collapsible system tray");
                }
            }

            Divider { subtle: true }

            SettingRow {
                label: "Auto-color folder names"
                type: "bool"
                value: Config.folderSmartContrast
                onChangedTo: (v) => HyprSettings.setConfig("folderSmartContrast", v, "Folder auto text color")
            }
        }
    }
}
