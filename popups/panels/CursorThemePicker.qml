import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import ".."

// Reusable cursor theme switcher & wallpaper-color cursor painter.
// Used in Settings -> Appearance and Settings -> Pointer -> Mouse.
ColumnLayout {
    id: root

    readonly property var sizeOptions: [
        { id: 24, label: "24px" },
        { id: 32, label: "32px" },
        { id: 40, label: "40px" },
        { id: 48, label: "48px" }
    ]

    readonly property var styleOptions: [
        { id: "accent",  label: "Accent" },
        { id: "surface", label: "Surface" },
        { id: "duo",     label: "Duo" }
    ]

    readonly property string activeStyleDesc: {
        const st = CursorTheme.colorStyle;
        if (st === "surface") return "Cursor body uses theme surface with a vibrant accent outline";
        if (st === "duo") return "Cursor body uses primary wallpaper accent with secondary outline";
        return "Cursor body painted in your wallpaper accent with a high-contrast outline";
    }

    Layout.fillWidth: true
    spacing: 10

    Component.onCompleted: {
        if (!Array.isArray(CursorTheme.themes) || CursorTheme.themes.length === 0) {
            CursorTheme.refreshThemes(false);
        }
    }

    // 1. Follow Wallpaper / Theme Colors + Paint Style + Size
    ColumnLayout {
        Layout.fillWidth: true
        spacing: Theme.appListGap

        BaseListItem {
            objectName: "setting-item:cursor_follow_theme"
            position: "first"
            showDivider: true
            headline: "Follow Theme Colors"
            supportingText: CursorTheme.followTheme
                ? "Automatically paints your active cursor to match wallpaper & theme colors"
                : "Use the installed cursor theme's original colors"
            leadingIcon: "paintbrush"
            interactive: true
            onClicked: {
                const next = !CursorTheme.followTheme;
                CursorTheme.setFollowTheme(next);
                Notify.status(next ? "Cursor follows theme colors" : "Using original cursor colors");
            }

            BaseSwitch {
                checked: CursorTheme.followTheme
                Accessible.role: Accessible.CheckBox
                Accessible.name: "Follow theme colors for cursor"
                onToggled: {
                    const next = !CursorTheme.followTheme;
                    CursorTheme.setFollowTheme(next);
                    Notify.status(next ? "Cursor follows theme colors" : "Using original cursor colors");
                }
            }
        }

        BaseListItem {
            visible: CursorTheme.followTheme
            objectName: "setting-item:cursor_color_style"
            position: "middle"
            showDivider: true
            headline: "Cursor Paint Style"
            supportingText: root.activeStyleDesc
            leadingIcon: "palette"

            BaseConnectedButtonGroup {
                buttonHeight: 28
                horizontalPadding: 10
                showCheckIcon: false
                currentValue: CursorTheme.colorStyle
                options: root.styleOptions
                onSelected: (v) => {
                    CursorTheme.setColorStyle(String(v));
                    Notify.status("Cursor paint style: " + String(v));
                }
            }
        }

        BaseListItem {
            objectName: "setting-item:cursor_size"
            position: "last"
            headline: "Cursor Size"
            supportingText: "Pointer size applied across Hyprland, GTK, and Wayland apps"
            leadingIcon: "pointer"

            BaseConnectedButtonGroup {
                buttonHeight: 28
                horizontalPadding: 9
                showCheckIcon: false
                currentValue: CursorTheme.selectedSize
                options: root.sizeOptions
                onSelected: (v) => {
                    CursorTheme.setCursorSize(Number(v));
                    Notify.status("Cursor size: " + String(v) + "px");
                }
            }
        }
    }

    // 2. Live Painted Preview Strip (subtle seamless surface row matching BaseListItem aesthetic)
    Rectangle {
        visible: CursorTheme.followTheme
        Layout.fillWidth: true
        implicitHeight: previewStripRow.implicitHeight + 20
        radius: Theme.appCardRadius
        color: Theme.surfaceContainer
        border.width: 1
        border.color: Theme.alpha(Theme.outline_variant, 0.65)

        RowLayout {
            id: previewStripRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 14
            anchors.rightMargin: 12
            spacing: 12

            // Subtle tonal preview wells (dark & soft neutral — no glaring pure-white squares)
            Row {
                spacing: 6

                Rectangle {
                    width: 44
                    height: 44
                    radius: Theme.appControlRadius
                    color: Theme.surfaceContainerLowest
                    border.width: 1
                    border.color: Theme.alpha(Theme.outline_variant, 0.55)

                    Image {
                        anchors.centerIn: parent
                        width: 30
                        height: 30
                        asynchronous: true
                        source: CursorTheme.themedPreviewPath.length > 0
                            ? ("file://" + CursorTheme.themedPreviewPath) : ""
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        mipmap: true
                    }
                }

                Rectangle {
                    width: 44
                    height: 44
                    radius: Theme.appControlRadius
                    color: Theme.alpha(Theme.fg1, Theme.isDark ? 0.16 : 0.08)
                    border.width: 1
                    border.color: Theme.alpha(Theme.outline_variant, 0.55)

                    Image {
                        anchors.centerIn: parent
                        width: 30
                        height: 30
                        asynchronous: true
                        source: CursorTheme.themedPreviewPath.length > 0
                            ? ("file://" + CursorTheme.themedPreviewPath) : ""
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        mipmap: true
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4

                Text {
                    Layout.fillWidth: true
                    text: CursorTheme.applying
                        ? ("Painting " + CursorTheme.selectedTheme + "…")
                        : ("Live Painted · " + CursorTheme.selectedTheme)
                    color: Theme.fg1
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                }

                RowLayout {
                    spacing: 10

                    Row {
                        spacing: 5
                        Rectangle {
                            width: 10; height: 10; radius: Theme.radiusCircular
                            anchors.verticalCenter: parent.verticalCenter
                            color: CursorTheme.paintedBodyColor.length > 0 ? CursorTheme.paintedBodyColor : Theme.primary
                            border.width: 1; border.color: Theme.alpha(Theme.fg1, 0.25)
                        }
                        Text {
                            text: "Fill"
                            color: Theme.fg3
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(9)
                        }
                    }

                    Row {
                        spacing: 5
                        Rectangle {
                            width: 10; height: 10; radius: Theme.radiusCircular
                            anchors.verticalCenter: parent.verticalCenter
                            color: CursorTheme.paintedOutlineColor.length > 0 ? CursorTheme.paintedOutlineColor : Theme.background
                            border.width: 1; border.color: Theme.alpha(Theme.fg1, 0.25)
                        }
                        Text {
                            text: "Outline"
                            color: Theme.fg3
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(9)
                        }
                    }

                    Row {
                        spacing: 5
                        Rectangle {
                            width: 10; height: 10; radius: Theme.radiusCircular
                            anchors.verticalCenter: parent.verticalCenter
                            color: CursorTheme.paintedAccentColor.length > 0 ? CursorTheme.paintedAccentColor : Theme.secondary
                            border.width: 1; border.color: Theme.alpha(Theme.fg1, 0.25)
                        }
                        Text {
                            text: "Spinner"
                            color: Theme.fg3
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.sf(9)
                        }
                    }
                }
            }

            BaseButton {
                variant: "tonal"
                size: "xs"
                icon: "refresh-cw"
                label: "Repaint"
                enabled: !CursorTheme.applying
                accessibleName: "Repaint cursor from current theme palette"
                onClicked: {
                    CursorTheme.scheduleApply(true);
                    Notify.status("Repainting cursor from theme palette…");
                }
            }
        }
    }

    // 3. Installed Cursor Themes Switcher (seamless tonal tiles matching Appearance cards)
    Rectangle {
        id: themesCard
        objectName: "setting-item:cursor_theme"
        Layout.fillWidth: true
        implicitHeight: themesCol.implicitHeight + 28
        radius: Theme.appCardRadius
        color: Theme.surfaceContainer
        border.width: 1
        border.color: Theme.alpha(Theme.outline_variant, 0.65)

        readonly property int themeCount: Array.isArray(CursorTheme.themes) ? CursorTheme.themes.length : 0
        readonly property bool useCarousel: themesCard.themeCount > 3

        ColumnLayout {
            id: themesCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 14
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        Layout.fillWidth: true
                        text: "Installed Cursor Themes (" + themesCard.themeCount + ")"
                        color: Theme.fg1
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        text: themesCard.useCarousel
                            ? "Scroll or use arrows to browse installed cursors"
                            : "Discovered in user and system icon directories"
                        color: Theme.fg3
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10)
                        elide: Text.ElideRight
                    }
                }

                RowLayout {
                    visible: themesCard.useCarousel
                    spacing: 4

                    BaseIconButton {
                        icon: "chevron-left"
                        variant: "tonal"
                        buttonSize: 26
                        iconSize: Theme.sf(13)
                        enabled: cursorCarousel.contentX > 2
                        accessibleName: "Scroll cursor themes left"
                        onClicked: cursorCarousel.stepBy(-1)
                    }

                    BaseIconButton {
                        icon: "chevron-right"
                        variant: "tonal"
                        buttonSize: 26
                        iconSize: Theme.sf(13)
                        enabled: cursorCarousel.contentX < Math.max(0, cursorCarousel.contentWidth - cursorCarousel.width - 2)
                        accessibleName: "Scroll cursor themes right"
                        onClicked: cursorCarousel.stepBy(1)
                    }
                }

                BaseButton {
                    variant: "text"
                    size: "xs"
                    icon: "refresh-cw"
                    label: CursorTheme.loading ? "Scanning…" : "Rescan"
                    enabled: !CursorTheme.loading
                    accessibleName: "Rescan installed cursor themes"
                    onClicked: CursorTheme.refreshThemes(true)
                }
            }

            // Equal-width row (<= 3 themes) or left-to-right horizontal carousel (> 3 themes)
            Flickable {
                id: cursorCarousel
                visible: themesCard.themeCount > 0
                Layout.fillWidth: true
                implicitHeight: Math.max(114, themeRow.implicitHeight)
                clip: true
                interactive: themesCard.useCarousel
                flickableDirection: Flickable.HorizontalFlick
                boundsBehavior: Flickable.StopAtBounds
                contentWidth: themesCard.useCarousel ? themeRow.implicitWidth : width
                contentHeight: height

                readonly property int cardSpacing: 10
                readonly property real cardWidth: {
                    const avail = Math.max(240, cursorCarousel.width);
                    if (!themesCard.useCarousel) {
                        const n = Math.max(1, Math.min(3, themesCard.themeCount));
                        return Math.floor((avail - cardSpacing * (n - 1)) / n);
                    }
                    return Math.max(156, Math.floor((avail - cardSpacing * 2) / 3.15));
                }

                function stepBy(dir) {
                    const maxX = Math.max(0, cursorCarousel.contentWidth - cursorCarousel.width);
                    const step = cursorCarousel.cardWidth + cursorCarousel.cardSpacing;
                    cursorCarousel.contentX = Math.max(0, Math.min(maxX, cursorCarousel.contentX + dir * step));
                }

                Behavior on contentX {
                    enabled: !cursorCarousel.dragging && !Config.reducedMotion
                    NumberAnimation {
                        duration: Theme.motionFastSpatialDuration
                        easing.type: Easing.OutCubic
                    }
                }

                Row {
                    id: themeRow
                    spacing: cursorCarousel.cardSpacing

                    Repeater {
                        model: CursorTheme.themes

                        delegate: Rectangle {
                            id: cTile
                            required property var modelData
                            required property int index

                            readonly property string tid: String(cTile.modelData.id || "")
                            readonly property string tname: String(cTile.modelData.name || cTile.tid)
                            readonly property string tsource: String(cTile.modelData.source || "system")
                            readonly property int tcount: Number(cTile.modelData.count || 0)
                            readonly property string tpreview: String(cTile.modelData.preview || "")
                            readonly property bool sel: CursorTheme.selectedTheme === cTile.tid

                            width: cursorCarousel.cardWidth
                            height: tileCol.implicitHeight + 20
                            radius: Theme.controlRadius
                            color: cTile.sel
                                ? Theme.alpha(Theme.primary, 0.14)
                                : (tileHover.hovered ? Theme.surfaceContainerHigh : Theme.surfaceContainerLow)
                            border.width: cTile.sel ? 2 : 1
                            border.color: cTile.sel
                                ? Theme.primary
                                : (tileHover.hovered ? Theme.alpha(Theme.fg1, 0.24) : Theme.alpha(Theme.outline_variant, 0.65))

                            Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
                            Behavior on border.color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

                            HoverHandler { id: tileHover }

                            ColumnLayout {
                                id: tileCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.margins: 10
                                spacing: 8

                                // Soft tonal preview well (blends with dark/light theme without jarring pure-white blocks)
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 48
                                    radius: Theme.appControlRadius
                                    color: Theme.alpha(Theme.fg1, Theme.isDark ? 0.08 : 0.06)
                                    clip: true

                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: 40
                                        height: 40
                                        radius: Theme.radiusCircular
                                        color: Theme.alpha(Theme.fg1, Theme.isDark ? 0.10 : 0.06)
                                    }

                                    Image {
                                        anchors.centerIn: parent
                                        width: 32
                                        height: 32
                                        source: cTile.tpreview.length > 0 ? ("file://" + cTile.tpreview) : ""
                                        fillMode: Image.PreserveAspectFit
                                        smooth: true
                                        mipmap: true
                                    }

                                    BaseIcon {
                                        visible: cTile.tpreview.length === 0
                                        anchors.centerIn: parent
                                        icon: "pointer"
                                        size: Theme.sf(18)
                                        color: Theme.primary
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 4

                                        Text {
                                            Layout.fillWidth: true
                                            text: cTile.tname
                                            color: cTile.sel ? Theme.primary : Theme.fg1
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.sf(10)
                                            font.bold: cTile.sel
                                            elide: Text.ElideRight
                                        }

                                        BaseIcon {
                                            visible: cTile.sel
                                            icon: "check"
                                            size: Theme.sf(12)
                                            color: Theme.primary
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: (cTile.tsource === "user" ? "User" : "System")
                                            + (cTile.tcount > 0 ? (" · " + cTile.tcount + " cursors") : "")
                                        color: Theme.fg3
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.sf(9)
                                        elide: Text.ElideRight
                                    }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    CursorTheme.selectTheme(cTile.tid);
                                    Notify.status(CursorTheme.followTheme
                                        ? ("Cursor: " + cTile.tname + " (themed)")
                                        : ("Cursor: " + cTile.tname));
                                }
                            }
                        }
                    }
                }

                WheelHandler {
                    enabled: themesCard.useCarousel
                    onWheel: (event) => {
                        const delta = event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x;
                        const maxX = Math.max(0, cursorCarousel.contentWidth - cursorCarousel.width);
                        cursorCarousel.contentX = Math.max(0, Math.min(maxX, cursorCarousel.contentX - delta * 0.7));
                    }
                }
            }

            Text {
                visible: !CursorTheme.loading && themesCard.themeCount === 0
                Layout.fillWidth: true
                text: "No XCursor themes found in ~/.local/share/icons, ~/.icons, or /usr/share/icons."
                color: Theme.fg3
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                wrapMode: Text.WordWrap
            }

            Text {
                visible: CursorTheme.lastError.length > 0
                Layout.fillWidth: true
                text: CursorTheme.lastError
                color: Theme.error
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                wrapMode: Text.WordWrap
            }
        }
    }
}
