import QtQuick
import QtQuick.Layouts
import Quickshell
import "../popups"
import "../popups/panels"
import ".."

// Base UI Appearance & Color preferences pane for the standalone Settings app.
ColumnLayout {
    id: root

    readonly property string modeValue: Config.autoThemeSchedule ? "auto" : (Theme.isDark ? "dark" : "light")
    readonly property string currentIconShape: (Config["iconShape"] !== undefined ? String(Config["iconShape"]) : "squircle")
    readonly property bool iconShapePadding: (Config["iconShapePadding"] !== undefined ? !!Config["iconShapePadding"] : true)

    readonly property var iconShapeOptions: [
        { id: "original", label: "Original" },
        { id: "square",   label: "Square" },
        { id: "rounded",  label: "Rounded" },
        { id: "squircle", label: "Squircle" },
        { id: "circle",   label: "Circle" }
    ]

    function traceShapePreview(ctx, w, h, shapeId) {
        const inset = 0.75;
        const rw = Math.max(1, w - inset * 2);
        const rh = Math.max(1, h - inset * 2);
        ctx.beginPath();
        if (shapeId === "square") {
            ctx.rect(inset, inset, rw, rh);
            return;
        }
        if (shapeId === "circle") {
            ctx.arc(w / 2, h / 2, Math.max(1, Math.min(w, h) / 2 - inset), 0, Math.PI * 2);
            ctx.closePath();
            return;
        }
        if (shapeId === "rounded") {
            const r = Math.min(rw, rh) * 0.24;
            const x0 = inset;
            const y0 = inset;
            const x1 = inset + rw;
            const y1 = inset + rh;
            ctx.moveTo(x0 + r, y0);
            ctx.lineTo(x1 - r, y0);
            ctx.arcTo(x1, y0, x1, y0 + r, r);
            ctx.lineTo(x1, y1 - r);
            ctx.arcTo(x1, y1, x1 - r, y1, r);
            ctx.lineTo(x0 + r, y1);
            ctx.arcTo(x0, y1, x0, y1 - r, r);
            ctx.lineTo(x0, y0 + r);
            ctx.arcTo(x0, y0, x0 + r, y0, r);
            ctx.closePath();
            return;
        }
        const cx = w / 2;
        const cy = h / 2;
        const a = Math.max(1, w / 2 - inset);
        const b = Math.max(1, h / 2 - inset);
        const exp = 2.0 / 4.2;
        const steps = 64;
        for (let i = 0; i <= steps; i++) {
            const t = (i / steps) * Math.PI * 2;
            const ct = Math.cos(t);
            const st = Math.sin(t);
            const px = cx + (ct < 0 ? -1 : 1) * a * Math.pow(Math.abs(ct), exp);
            const py = cy + (st < 0 ? -1 : 1) * b * Math.pow(Math.abs(st), exp);
            if (i === 0)
                ctx.moveTo(px, py);
            else
                ctx.lineTo(px, py);
        }
        ctx.closePath();
    }

    readonly property var presetCards: [
        { id: "vercel-black", label: "Vercel",      bg: "#050505", surf: "#141414", fg: "#ededed", acc: "#4688df", acc2: "#df8957" },
        { id: "catppuccin",   label: "Catppuccin",  bg: "#1e1e2e", surf: "#313244", fg: "#cdd6f4", acc: "#cba6f7", acc2: "#f5c2e7" },
        { id: "nord",         label: "Nord",        bg: "#2e3440", surf: "#3b4252", fg: "#eceff4", acc: "#88c0d0", acc2: "#81a1c1" },
        { id: "tokyo-night",  label: "Tokyo Night", bg: "#1a1b26", surf: "#24283b", fg: "#c0caf5", acc: "#7aa2f7", acc2: "#bb9af7" },
        { id: "gruvbox",      label: "Gruvbox",     bg: "#282828", surf: "#3c3836", fg: "#ebdbb2", acc: "#fabd2f", acc2: "#fe8019" },
        { id: "rose-pine",    label: "Rosé Pine",   bg: "#191724", surf: "#26233a", fg: "#e0def4", acc: "#ebbcba", acc2: "#c4a7e7" },
        { id: "dracula",      label: "Dracula",     bg: "#282a36", surf: "#44475a", fg: "#f8f8f2", acc: "#bd93f9", acc2: "#ff79c6" },
        { id: "kanagawa",     label: "Kanagawa",    bg: "#1f1f28", surf: "#2a2a37", fg: "#dcd7ba", acc: "#7e9cd8", acc2: "#957fb8" },
        { id: "everforest",   label: "Everforest",  bg: "#2d353b", surf: "#3d484d", fg: "#d3c6aa", acc: "#a7c080", acc2: "#83c092" },
        { id: "one-dark",     label: "One Dark",    bg: "#282c34", surf: "#353b45", fg: "#abb2bf", acc: "#61afef", acc2: "#c678dd" },
        { id: "solarized",    label: "Solarized",   bg: "#002b36", surf: "#073642", fg: "#eee8d5", acc: "#268bd2", acc2: "#2aa198" },
        { id: "monokai",      label: "Monokai",     bg: "#272822", surf: "#3e3d32", fg: "#f8f8f2", acc: "#a6e22e", acc2: "#f92672" },
        { id: "ayu",          label: "Ayu",         bg: "#0b0e14", surf: "#131721", fg: "#bfbdb6", acc: "#e6b450", acc2: "#59c2ff" },
        { id: "oxocarbon",    label: "Oxocarbon",   bg: "#161616", surf: "#262626", fg: "#f2f4f8", acc: "#ff7eb6", acc2: "#3ddbd9" }
    ]

    spacing: 20

    // =========================================================================
    // 1. COLOR MODE (Base UI Connected Button Group inside BaseCard)
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            Layout.leftMargin: 4
            text: "Style"
            color: Theme.primary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
        }

        BaseCard {
            variant: "elevated"
            padding: 16
            spacing: 12

            BaseConnectedButtonGroup {
                Layout.fillWidth: true
                fillWidth: true
                buttonHeight: 38
                showCheckIcon: false
                currentValue: root.modeValue
                options: [
                    { id: "light", label: "Light", icon: "sun" },
                    { id: "dark",  label: "Dark",  icon: "moon" },
                    { id: "auto",  label: "Auto",  icon: "clock" }
                ]
                onSelected: (v) => {
                    const s = String(v);
                    if (s === "auto") {
                        HyprSettings.setConfig("autoThemeSchedule", true, "Auto day/night schedule");
                    } else {
                        HyprSettings.setConfig("autoThemeSchedule", false, "Auto day/night schedule");
                        Theme.setMode(s);
                    }
                }
            }

            RowLayout {
                visible: Config.autoThemeSchedule
                Layout.fillWidth: true
                spacing: 14

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: "Day / Night Schedule Hours"
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: Font.Medium
                    }
                    Text {
                        Layout.fillWidth: true
                        text: "Scroll or click to pick Light (" + Config.dayThemeHour + ":00) and Dark (" + Config.nightThemeHour + ":00) switch times."
                        color: Theme.on_surface_variant
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        wrapMode: Text.WordWrap
                    }
                }

                BaseScrollField {
                    label: "Day hour"
                    fieldWidth: 74
                    fieldHeight: 74
                    currentValue: Config.dayThemeHour
                    values: [5, 6, 7, 8, 9, 10, 11].map(h => ({ value: h, label: h + ":00" }))
                    onValueSelected: (h) => HyprSettings.setConfig("dayThemeHour", Number(h), "Day theme hour")
                }

                BaseScrollField {
                    label: "Night hour"
                    fieldWidth: 74
                    fieldHeight: 74
                    currentValue: Config.nightThemeHour
                    values: [16, 17, 18, 19, 20, 21, 22, 23].map(h => ({ value: h, label: h + ":00" }))
                    onValueSelected: (h) => HyprSettings.setConfig("nightThemeHour", Number(h), "Night theme hour")
                }
            }
        }
    }

    // =========================================================================
    // 2. THEME PALETTE PRESETS (Horizontal Carousel + Segmented List Options)
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                Layout.fillWidth: true
                Layout.leftMargin: 4
                text: "Color Palette"
                color: Theme.primary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
            }

            BaseButton {
                variant: "tonal"
                size: "xs"
                icon: "refresh-cw"
                label: "Reapply Palette"
                onClicked: {
                    Theme.reapply();
                    Notify.status("Reapplying theme palette…");
                }
            }
        }

        // Base UI Horizontal Preset Carousel (scroll wheel or drag to browse)
        BaseCarousel {
            carouselHeight: 92
            itemSpacing: 10
            model: root.presetCards
            delegate: Rectangle {
                id: pCard
                required property var modelData
                readonly property bool sel: Theme.inspiration === modelData.id

                width: sel ? 184 : 156
                height: 88
                radius: Theme.windowRounding
                color: pCard.modelData.bg
                border.width: pCard.sel ? 2 : 1
                border.color: pCard.sel ? Theme.primary : (pcM.containsMouse ? Theme.alpha(Theme.foreground, 0.35) : Theme.outline_variant)
                clip: true

                Behavior on width {
                    NumberAnimation {
                        duration: Theme.motionDefaultSpatialDuration
                        easing.type: Easing.OutCubic
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    color: Theme.stateLayer(Qt.color(pCard.modelData.fg), pcM.containsMouse, pcM.pressed, false)
                }

                Rectangle {
                    x: 10; y: 10; width: parent.width - 20; height: 7
                    radius: Theme.windowRounding
                    color: pCard.modelData.surf
                    Rectangle { x: 4; anchors.verticalCenter: parent.verticalCenter; width: 18; height: 3; radius: Theme.windowRounding; color: pCard.modelData.acc }
                    Rectangle { anchors.right: parent.right; anchors.rightMargin: 4; anchors.verticalCenter: parent.verticalCenter; width: 10; height: 3; radius: Theme.windowRounding; color: Theme.alpha(Qt.color(pCard.modelData.fg), 0.55) }
                }

                RowLayout {
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                    anchors.leftMargin: 10; anchors.rightMargin: 10; anchors.topMargin: 24
                    spacing: 6

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 24
                        radius: Theme.windowRounding
                        color: pCard.modelData.surf
                        Column {
                            x: 6; anchors.verticalCenter: parent.verticalCenter; spacing: 3
                            Rectangle { width: 26; height: 3; radius: Theme.windowRounding; color: Theme.alpha(Qt.color(pCard.modelData.fg), 0.86) }
                            Rectangle { width: 18; height: 2.5; radius: Theme.windowRounding; color: Theme.alpha(Qt.color(pCard.modelData.fg), 0.36) }
                        }
                    }

                    Row {
                        spacing: 4
                        Rectangle { width: 18; height: 24; radius: Theme.windowRounding; color: pCard.modelData.acc }
                        Rectangle { width: 18; height: 24; radius: Theme.windowRounding; color: pCard.modelData.acc2 }
                    }
                }

                RowLayout {
                    anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                    anchors.leftMargin: 10; anchors.rightMargin: 8; anchors.bottomMargin: 8
                    spacing: 4

                    Text {
                        Layout.fillWidth: true
                        text: pCard.modelData.label
                        elide: Text.ElideRight
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        font.bold: true
                        color: pCard.modelData.fg
                    }

                    Rectangle {
                        visible: pCard.sel
                        Layout.preferredWidth: 18
                        Layout.preferredHeight: 18
                        radius: Theme.appPillRadius
                        color: Theme.primary
                        BaseIcon {
                            anchors.centerIn: parent
                            icon: "check"
                            size: Theme.sf(11)
                            weight: 600
                            color: Theme.on_primary
                        }
                    }
                }

                MouseArea {
                    id: pcM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        Theme.setPreset(pCard.modelData.id, Config.themeMatchWallpaper);
                        Notify.status(Config.themeMatchWallpaper
                            ? ("Theme: " + pCard.modelData.label + " + matched wallpaper")
                            : ("Theme: " + pCard.modelData.label));
                    }
                }
            }
        }

        // Base UI Segmented List for Palette & Wallpaper Behavior
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.appListGap

            BaseListItem {
                position: "first"
                showDivider: true
                headline: "Match Wallpaper to Palette"
                supportingText: "Automatically switch to a wallpaper matching the selected preset"
                BaseSwitch {
                    checked: Config.themeMatchWallpaper
                    onToggled: HyprSettings.setConfig("themeMatchWallpaper", !Config.themeMatchWallpaper, "Match wallpaper to theme")
                }
            }

            BaseListItem {
                position: "middle"
                showDivider: true
                headline: "Accent Color Source"
                supportingText: "Balance extracted wallpaper colors with preset accents"
                BaseConnectedButtonGroup {
                    buttonHeight: 28
                    horizontalPadding: 10
                    showCheckIcon: false
                    currentValue: Theme.accentStrength <= 0.35 ? "wp" : (Theme.accentStrength >= 0.9 ? "preset" : "balanced")
                    options: [
                        { id: "wp",       label: "Wallpaper" },
                        { id: "balanced", label: "Balanced" },
                        { id: "preset",   label: "Preset" }
                    ]
                    onSelected: (v) => {
                        const s = String(v);
                        Theme.setStrength("accents", s === "wp" ? 0.15 : (s === "preset" ? 1.0 : 0.75));
                    }
                }
            }

            BaseListItem {
                position: "last"
                headline: "Desktop Wallpaper"
                supportingText: Number(Config.wallpaperSlideshowMinutes) > 0
                    ? ("Auto-rotating every " + Config.wallpaperSlideshowMinutes + " min")
                    : "Choose a static background or enable rotation"
                BaseConnectedButtonGroup {
                    buttonHeight: 28
                    horizontalPadding: 8
                    showCheckIcon: false
                    currentValue: Number(Config.wallpaperSlideshowMinutes)
                    options: [
                        { value: 0,  label: "Static" },
                        { value: 15, label: "15m" },
                        { value: 30, label: "30m" },
                        { value: 60, label: "1h" }
                    ]
                    onSelected: (v) => Config.set("wallpaperSlideshowMinutes", Number(v))
                }
                BaseButton {
                    variant: "tonal"
                    size: "xs"
                    icon: "wallpaper"
                    label: "Browse…"
                    onClicked: Quickshell.execDetached(["quickshell", "ipc", "call", "wallpaper", "open"])
                }
            }
        }
    }

    // =========================================================================
    // 3. APP ICON SHAPE (5 live visual preview tiles + Uniform Backdrop toggle)
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 10

        Text {
            Layout.leftMargin: 4
            text: "App Icon Shape"
            color: Theme.primary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
        }

        BaseCard {
            variant: "elevated"
            padding: 14
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Repeater {
                    model: root.iconShapeOptions
                    delegate: Rectangle {
                        id: shapeTile
                        required property var modelData
                        readonly property bool sel: root.currentIconShape === String(modelData.id)

                        Layout.fillWidth: true
                        implicitHeight: 82
                        radius: Theme.controlRadius
                        color: shapeTile.sel
                            ? Theme.alpha(Theme.primary, 0.14)
                            : (shapeTileM.containsMouse ? Theme.surfaceContainerHigh : Theme.surfaceContainerLow)
                        border.width: shapeTile.sel ? 2 : 1
                        border.color: shapeTile.sel
                            ? Theme.primary
                            : (shapeTileM.containsMouse ? Theme.alpha(Theme.foreground, 0.30) : Theme.outline_variant)

                        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
                        Behavior on border.color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 6

                            Canvas {
                                id: shapePreview
                                Layout.alignment: Qt.AlignHCenter
                                Layout.preferredWidth: 38
                                Layout.preferredHeight: 38
                                antialiasing: true
                                renderTarget: Canvas.Image
                                renderStrategy: Canvas.Cooperative

                                readonly property bool paddedMode: root.iconShapePadding
                                readonly property bool selectedTile: shapeTile.sel
                                readonly property color primaryCol: Theme.primary
                                readonly property color accentCol: Theme.tertiary !== undefined ? Theme.tertiary : Theme.secondary
                                readonly property color plateCol: Theme.surfaceContainerHighest
                                readonly property color borderCol: shapeTile.sel ? Theme.primary : Theme.alpha(Theme.outline_variant, 0.9)

                                function repaintPreview() {
                                    if (available && width > 0 && height > 0)
                                        requestPaint();
                                }

                                onAvailableChanged: repaintPreview()
                                onWidthChanged: repaintPreview()
                                onHeightChanged: repaintPreview()
                                onPaddedModeChanged: repaintPreview()
                                onSelectedTileChanged: repaintPreview()
                                onPrimaryColChanged: repaintPreview()
                                onAccentColChanged: repaintPreview()
                                onPlateColChanged: repaintPreview()
                                onBorderColChanged: repaintPreview()

                                onPaint: {
                                    const w = width;
                                    const h = height;
                                    if (w <= 0 || h <= 0)
                                        return;
                                    const ctx = getContext("2d");
                                    if (!ctx)
                                        return;
                                    ctx.clearRect(0, 0, w, h);

                                    const sid = String(shapeTile.modelData.id);
                                    if (sid === "original") {
                                        // Unclipped freeform icon silhouette preview
                                        ctx.save();
                                        ctx.fillStyle = primaryCol;
                                        ctx.beginPath();
                                        ctx.moveTo(w * 0.50, h * 0.12);
                                        ctx.lineTo(w * 0.86, h * 0.42);
                                        ctx.lineTo(w * 0.72, h * 0.88);
                                        ctx.lineTo(w * 0.28, h * 0.88);
                                        ctx.lineTo(w * 0.14, h * 0.42);
                                        ctx.closePath();
                                        ctx.fill();

                                        ctx.fillStyle = accentCol;
                                        ctx.beginPath();
                                        ctx.arc(w * 0.50, h * 0.54, w * 0.19, 0, Math.PI * 2);
                                        ctx.fill();
                                        ctx.restore();
                                        return;
                                    }

                                    ctx.save();
                                    root.traceShapePreview(ctx, w, h, sid);
                                    ctx.clip();

                                    if (paddedMode) {
                                        ctx.fillStyle = plateCol;
                                        ctx.fillRect(0, 0, w, h);

                                        // Inner colorful emblem inset by ~18%
                                        ctx.fillStyle = primaryCol;
                                        ctx.beginPath();
                                        ctx.moveTo(w * 0.50, h * 0.21);
                                        ctx.lineTo(w * 0.79, h * 0.45);
                                        ctx.lineTo(w * 0.68, h * 0.79);
                                        ctx.lineTo(w * 0.32, h * 0.79);
                                        ctx.lineTo(w * 0.21, h * 0.45);
                                        ctx.closePath();
                                        ctx.fill();

                                        ctx.fillStyle = accentCol;
                                        ctx.beginPath();
                                        ctx.arc(w * 0.50, h * 0.53, w * 0.14, 0, Math.PI * 2);
                                        ctx.fill();
                                    } else {
                                        // Edge-to-edge full bleed icon fill
                                        ctx.fillStyle = primaryCol;
                                        ctx.fillRect(0, 0, w, h);

                                        ctx.fillStyle = accentCol;
                                        ctx.beginPath();
                                        ctx.moveTo(0, h * 0.62);
                                        ctx.lineTo(w, h * 0.28);
                                        ctx.lineTo(w, h);
                                        ctx.lineTo(0, h);
                                        ctx.closePath();
                                        ctx.fill();

                                        ctx.fillStyle = plateCol;
                                        ctx.beginPath();
                                        ctx.arc(w * 0.50, h * 0.50, w * 0.17, 0, Math.PI * 2);
                                        ctx.fill();
                                    }
                                    ctx.restore();

                                    ctx.save();
                                    root.traceShapePreview(ctx, w, h, sid);
                                    ctx.lineWidth = 1.25;
                                    ctx.strokeStyle = borderCol;
                                    ctx.stroke();
                                    ctx.restore();
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                text: shapeTile.modelData.label
                                color: shapeTile.sel ? Theme.primary : Theme.foreground
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.sf(10)
                                font.bold: shapeTile.sel
                            }
                        }

                        Rectangle {
                            visible: shapeTile.sel
                            anchors.top: parent.top
                            anchors.right: parent.right
                            anchors.topMargin: 5
                            anchors.rightMargin: 5
                            width: 14
                            height: 14
                            radius: Theme.appPillRadius
                            color: Theme.primary

                            BaseIcon {
                                anchors.centerIn: parent
                                icon: "check"
                                size: Theme.sf(9)
                                weight: 600
                                color: Theme.on_primary
                            }
                        }

                        MouseArea {
                            id: shapeTileM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                HyprSettings.setConfig("iconShape", String(shapeTile.modelData.id), "App icon shape");
                            }
                        }
                    }
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.appListGap

            BaseListItem {
                position: "single"
                headline: "Uniform Icon Backdrop"
                supportingText: "Place irregular app icons on a matching themed shape plate so every app icon shares one silhouette"
                BaseSwitch {
                    checked: root.iconShapePadding
                    onToggled: HyprSettings.setConfig("iconShapePadding", !root.iconShapePadding, "Uniform icon backdrop")
                }
            }
        }
    }

    // =========================================================================
    // 4. WINDOW BORDERS
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            Layout.leftMargin: 4
            text: "Window Borders"
            color: Theme.primary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
        }

        WindowBorderPicker {
            Layout.fillWidth: true
        }
    }

    // =========================================================================
    // 5. CURSOR THEME & WALLPAPER COLOR PAINTING
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            Layout.leftMargin: 4
            text: "Cursor"
            color: Theme.primary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.bold: true
        }

        CursorThemePicker {
            Layout.fillWidth: true
        }
    }
}
