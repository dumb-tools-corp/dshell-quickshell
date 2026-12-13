import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import ".."
import "../popups"
import "../popups/panels"
import "./settings"

// Expanded, cohesive Material 3 Expressive (with Brutalist parity) Settings Center.
// Chromeless header — Tab / Shift+Tab cycles tabs, Escape / Super+Q / backdrop dismisses.
// IPC: quickshell ipc call settings toggle | open [tab] | close | isOpen
Scope {
    id: root

    property bool open: false
    property bool windowLoaded: false
    property string activeTab: "appearance"   // "appearance" | "bar" | "launcher" | "general" | "system"
    property string query: ""

    readonly property var targetScreen: ShellState.focusedScreen

    readonly property var tabs: [
        { id: "appearance", label: "Appearance", glyph: "palette" },
        { id: "bar",        label: "Bar",        glyph: "dashboard" },
        { id: "launcher",   label: "Launcher",   glyph: "search" },
        { id: "general",    label: "General",    glyph: "settings" },
        { id: "system",     label: "System",     glyph: "desktop_windows" }
    ]

    readonly property var searchIndex: [
        { title: "Theme & Presets",        desc: "14 palettes (Gruvbox, Catppuccin, Nord, Tokyo Night…) + wallpaper matching", tab: "appearance", kw: "theme dark light auto catppuccin nord tokyo gruvbox rose dracula kanagawa everforest vercel solarized monokai ayu oxocarbon preset wallpaper" },
        { title: "UI Style & Rounding",    desc: "Switch between Brutalist (0px), Subtle, and Material 3 Expressive",           tab: "appearance", kw: "style material m3 expressive brutalist corner radius rounding shape pill" },
        { title: "Typography & Motion",    desc: "UI font scale and Hyprland spring animations",                                tab: "appearance", kw: "font size scale typography animations motion speed spring" },
        { title: "Window & Compositor",    desc: "Hyprland active opacity, blur strength, and inner/outer gaps",                tab: "appearance", kw: "window opacity blur gaps border hyprland" },
        { title: "Bar Styles",             desc: "Classic (ChromeOS M3 shelf), Minimal standard bar, or natural Sidebar",       tab: "bar",        kw: "bar style classic minimal sidebar chromeos vertical top bottom left right shelf" },
        { title: "Bar Elements Editor",    desc: "Add, remove, reorder and move every bar module across all zones",             tab: "bar",        kw: "bar modules elements layout editor zones tray hidden transparent opacity autohide" },
        { title: "Launcher & dsearch",     desc: "Collapsible mode, web search URL, editors, filters, OCR & indexing",          tab: "launcher",   kw: "launcher dsearch collapsible editor pdf ocr index folders models watcher" },
        { title: "Desktop & Overlays",     desc: "Desktop widgets, grid snap, smart folder contrast, OSD & window snap",        tab: "general",    kw: "desktop widgets grid snap folder contrast osd volume brightness fullscreen" },
        { title: "Lock Screen",            desc: "Privacy mode, power actions, and lock grace period",                          tab: "general",    kw: "lock screen privacy grace power pam" },
        { title: "Wallpaper Slideshow",    desc: "Automatic wallpaper rotation interval and battery pause",                     tab: "general",    kw: "slideshow wallpaper interval battery" },
        { title: "System & Hardware",      desc: "Standalone Displays, Audio, Wi-Fi, Bluetooth, Battery & System Status",       tab: "system",     kw: "display monitor audio wifi bluetooth battery power status health" }
    ]

    readonly property var searchResults: {
        const q = root.query.trim().toLowerCase();
        if (q.length === 0) return [];
        const terms = q.split(/\s+/).filter(t => t.length > 0);
        const out = [];
        for (let i = 0; i < searchIndex.length; i++) {
            const it = searchIndex[i];
            const hay = (it.title + " " + it.desc + " " + it.kw).toLowerCase();
            let ok = true;
            for (let j = 0; j < terms.length; j++) {
                if (hay.indexOf(terms[j]) < 0) { ok = false; break; }
            }
            if (ok) out.push(it);
        }
        return out;
    }

    function syncOpenFlag(isOpen) {
        if (isOpen) Quickshell.execDetached(["sh", "-c", "touch \"${XDG_RUNTIME_DIR:-/tmp}/dshell_settings_open\""]);
        else Quickshell.execDetached(["sh", "-c", "rm -f \"${XDG_RUNTIME_DIR:-/tmp}/dshell_settings_open\""]);
    }

    function doToggle() { if (root.open) root.close(); else root.doOpen(""); }
    function doOpen(tab) {
        if (ShellState.screenLocked) return;
        const t = String(tab || "").trim().toLowerCase();
        if (t.length > 0 && isValidTab(t)) root.activeTab = t;
        root.query = "";
        root.open = true;
    }
    function close() { root.open = false; }

    function isValidTab(id) {
        for (let i = 0; i < tabs.length; i++) if (tabs[i].id === id) return true;
        return false;
    }
    function selectTab(id) {
        if (!isValidTab(id)) return;
        root.query = "";
        root.activeTab = id;
    }
    function cycleTab(step) {
        let idx = 0;
        for (let i = 0; i < tabs.length; i++) if (tabs[i].id === root.activeTab) { idx = i; break; }
        const next = (idx + step + tabs.length) % tabs.length;
        selectTab(tabs[next].id);
    }

    Timer {
        id: closeAnimTimer
        interval: Theme.isExpressive ? 240 : 165
        repeat: false
        onTriggered: if (!root.open) root.windowLoaded = false
    }

    onOpenChanged: {
        syncOpenFlag(root.open);
        if (root.open) {
            closeAnimTimer.stop();
            root.windowLoaded = true;
            HyprSettings.markActive(true);
        } else {
            HyprSettings.markActive(false);
            if (root.windowLoaded) closeAnimTimer.restart();
        }
    }
    Component.onDestruction: syncOpenFlag(false)

    LazyLoader {
        active: root.windowLoaded
        onActiveChanged: if (!active) Qt.callLater(gc)

        PanelWindow {
            id: win
            screen: root.targetScreen
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-settings"
            WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            property bool entered: false
            readonly property bool anySubInputEditing: (root.activeTab === "launcher" && launcherPanel.editingText) || searchInput.activeFocus

            Component.onCompleted: Qt.callLater(() => { win.entered = root.open; })
            Connections {
                target: root
                function onOpenChanged() { win.entered = root.open; if (root.open) bodyScroll.contentY = 0; }
                function onActiveTabChanged() { bodyScroll.contentY = 0; }
            }

            Shortcut {
                sequence: "Escape"
                enabled: root.open && !(root.activeTab === "launcher" && launcherPanel.editingText)
                onActivated: {
                    if (searchInput.activeFocus && root.query.length > 0) root.query = "";
                    else if (searchInput.activeFocus) searchInput.focus = false;
                    else if (root.query.length > 0) root.query = "";
                    else if (root.activeTab === "launcher" && launcherPanel.page !== "") launcherPanel.goBack();
                    else root.close();
                }
            }
            Shortcut {
                sequence: "/"
                enabled: root.open && !win.anySubInputEditing
                onActivated: { searchInput.forceActiveFocus(); searchInput.selectAll(); }
            }
            // Tab Mode: cycle through Settings tabs seamlessly
            Shortcut {
                sequence: "Tab"
                enabled: root.open && !win.anySubInputEditing
                onActivated: root.cycleTab(1)
            }
            Shortcut {
                sequence: "Shift+Tab"
                enabled: root.open && !win.anySubInputEditing
                onActivated: root.cycleTab(-1)
            }
            Shortcut { sequence: "Ctrl+1"; enabled: root.open; onActivated: root.selectTab("appearance") }
            Shortcut { sequence: "Ctrl+2"; enabled: root.open; onActivated: root.selectTab("bar") }
            Shortcut { sequence: "Ctrl+3"; enabled: root.open; onActivated: root.selectTab("launcher") }
            Shortcut { sequence: "Ctrl+4"; enabled: root.open; onActivated: root.selectTab("general") }
            Shortcut { sequence: "Ctrl+5"; enabled: root.open; onActivated: root.selectTab("system") }

            FocusScope {
                anchors.fill: parent
                focus: true

                Keys.onPressed: (ev) => {
                    if ((ev.modifiers & Qt.MetaModifier) && ev.key === Qt.Key_Q) {
                        ev.accepted = true;
                        root.close();
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    color: Qt.rgba(0, 0, 0, Theme.isDark ? 0.52 : 0.34)
                    opacity: win.entered ? 1.0 : 0.0
                    Behavior on opacity { NumberAnimation { duration: Theme.motionFastEffectsDuration; easing.type: Easing.OutCubic } }
                    MouseArea { anchors.fill: parent; onClicked: root.close() }
                }

                // Expanded Settings Center surface (920 x 620, screen-clamped)
                Rectangle {
                    id: card
                    width: Math.min(920, parent.width - 40)
                    height: Math.min(620, parent.height - 64)
                    anchors.centerIn: parent
                    radius: Theme.dialogRadius
                    color: Theme.isExpressive ? Theme.surfaceContainerLow : Theme.surface
                    border.width: Theme.isExpressive ? 1 : Theme.popupBorderWidth
                    border.color: Theme.isExpressive ? Theme.alpha(Theme.outline_variant, 0.75) : Theme.popupBorderColor
                    clip: true
                    opacity: win.entered ? 1.0 : 0.0
                    scale: win.entered ? 1.0 : 0.95

                    Behavior on opacity { NumberAnimation { duration: Theme.motionFastEffectsDuration; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: Theme.motionDefaultSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionDefaultOvershoot } }

                    MouseArea { anchors.fill: parent }

                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 0

                        // Chromeless Header: SearchBar + optional Undo + Centered M3 Pill Tab Rail (with Tab hint)
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.leftMargin: 24
                            Layout.rightMargin: 24
                            Layout.topMargin: 16
                            Layout.bottomMargin: 12
                            spacing: 10

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 38
                                    radius: Theme.isExpressive ? 19 : Theme.controlRadius
                                    color: Theme.isExpressive ? Theme.surfaceContainerHigh : Theme.alpha(Theme.surface_variant, 0.72)
                                    border.width: searchInput.activeFocus ? 1.5 : (Theme.isExpressive ? 0 : 1)
                                    border.color: searchInput.activeFocus ? Theme.primary : Theme.outline_variant
                                    Behavior on border.color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 14; anchors.rightMargin: 10
                                        spacing: 8

                                        M3Icon { icon: "search"; size: Theme.fontSize; color: searchInput.activeFocus ? Theme.primary : Theme.on_surface_variant }

                                        TextInput {
                                            id: searchInput
                                            Layout.fillWidth: true; Layout.fillHeight: true
                                            verticalAlignment: TextInput.AlignVCenter
                                            clip: true; text: root.query; selectByMouse: true
                                            selectionColor: Theme.primary; selectedTextColor: Theme.on_primary
                                            font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; color: Theme.foreground
                                            onTextEdited: root.query = text
                                            Text {
                                                visible: searchInput.text.length === 0
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: "Search settings…"
                                                font: searchInput.font; color: Theme.on_surface_variant; opacity: 0.72
                                            }
                                        }

                                        Rectangle {
                                            visible: root.query.length === 0
                                            implicitWidth: 22; implicitHeight: 22
                                            radius: Theme.isExpressive ? 11 : Theme.radiusSm
                                            color: Theme.surfaceContainer
                                            Text { anchors.centerIn: parent; text: "/"; font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10); font.bold: true; color: Theme.on_surface_variant }
                                        }

                                        Rectangle {
                                            visible: root.query.length > 0
                                            implicitWidth: 22; implicitHeight: 22
                                            radius: Theme.isExpressive ? 11 : Theme.radiusSm
                                            color: clrSearchM.containsMouse ? Theme.surfaceContainerHighest : "transparent"
                                            M3Icon { anchors.centerIn: parent; icon: "close"; size: Theme.fontSizeSmall; color: Theme.on_surface_variant }
                                            MouseArea { id: clrSearchM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.query = "" }
                                        }
                                    }
                                }

                                Rectangle {
                                    visible: HyprSettings.history.length > 0
                                    implicitWidth: undoRow.implicitWidth + 20
                                    implicitHeight: 38
                                    radius: Theme.isExpressive ? 19 : Theme.controlRadius
                                    color: undoM.containsMouse ? Theme.primaryContainer : Theme.surfaceContainerHigh
                                    border.width: Theme.isExpressive ? 0 : 1
                                    border.color: undoM.containsMouse ? Theme.primary : Theme.outline_variant
                                    Row {
                                        id: undoRow; anchors.centerIn: parent; spacing: 6
                                        M3Icon { anchors.verticalCenter: parent.verticalCenter; icon: "undo"; size: Theme.fontSizeSmall; color: Theme.primary }
                                        Text { anchors.verticalCenter: parent.verticalCenter; text: "Undo (" + HyprSettings.history.length + ")"; font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10); font.bold: true; color: undoM.containsMouse && Theme.isExpressive ? Theme.onPrimaryContainer : Theme.foreground }
                                    }
                                    MouseArea { id: undoM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (HyprSettings.history.length > 0) HyprSettings.undoOne(HyprSettings.history[0].id) }
                                }
                            }

                            RowLayout {
                                Layout.alignment: Qt.AlignHCenter
                                spacing: 8

                                Rectangle {
                                    implicitWidth: Math.min(card.width - 110, tabRow.implicitWidth + 10)
                                    implicitHeight: 36
                                    radius: Theme.isExpressive ? 18 : Theme.cardRadius
                                    color: Theme.isExpressive ? Theme.surfaceContainerHigh : Theme.alpha(Theme.surface_variant, 0.72)
                                    border.width: Theme.isExpressive ? 0 : 1
                                    border.color: Theme.outline_variant

                                    Row {
                                        id: tabRow; anchors.centerIn: parent; spacing: 3
                                        Repeater {
                                            model: root.tabs
                                            delegate: Rectangle {
                                                id: tabPill
                                                required property var modelData
                                                readonly property bool sel: root.query.length === 0 && root.activeTab === modelData.id
                                                width: tabInner.implicitWidth + 22; height: 28
                                                radius: Theme.isExpressive ? 14 : Theme.controlRadius
                                                color: sel ? (Theme.isExpressive ? Theme.primaryContainer : Theme.alpha(Theme.primary, 0.20))
                                                           : (tabM.containsMouse ? Theme.alpha(Theme.foreground, 0.06) : "transparent")
                                                border.width: (!Theme.isExpressive && sel) ? 1 : 0
                                                border.color: Theme.alpha(Theme.primary, 0.50)
                                                scale: tabM.pressed ? 0.96 : 1.0
                                                Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
                                                Behavior on scale { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionFastOvershoot } }

                                                Row {
                                                    id: tabInner; anchors.centerIn: parent; spacing: 6
                                                    M3Icon { anchors.verticalCenter: parent.verticalCenter; icon: tabPill.modelData.glyph; size: Theme.fontSizeSmall; color: tabPill.sel ? (Theme.isExpressive ? Theme.onPrimaryContainer : Theme.primary) : Theme.on_surface_variant }
                                                    Text { anchors.verticalCenter: parent.verticalCenter; text: tabPill.modelData.label; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: tabPill.sel; color: tabPill.sel ? (Theme.isExpressive ? Theme.onPrimaryContainer : Theme.foreground) : Theme.on_surface_variant }
                                                }
                                                MouseArea { id: tabM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.selectTab(tabPill.modelData.id) }
                                            }
                                        }
                                    }
                                }

                                Rectangle {
                                    implicitWidth: tabHintTxt.implicitWidth + 14; implicitHeight: 24
                                    radius: Theme.isExpressive ? 12 : Theme.radiusSm
                                    color: Theme.surfaceContainerHigh
                                    border.width: Theme.isExpressive ? 0 : 1; border.color: Theme.outline_variant
                                    Text { id: tabHintTxt; anchors.centerIn: parent; text: "Tab ⇄"; font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9); font.bold: true; color: Theme.on_surface_variant }
                                }
                            }
                        }

                        Divider { subtle: true }

                        // System Tab uses a dedicated 2-pane non-scrolling root so left rail stays fixed
                        SettingsSystemTab {
                            visible: root.query.trim().length === 0 && root.activeTab === "system"
                            active: root.open && root.activeTab === "system"
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            onRequestDismiss: root.close()
                        }

                        // Scrollable Body for Search, Appearance, Bar, Launcher, General
                        Flickable {
                            id: bodyScroll
                            visible: !(root.query.trim().length === 0 && root.activeTab === "system")
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            contentWidth: width
                            contentHeight: bodyWrap.implicitHeight + 36
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds

                            ColumnLayout {
                                id: bodyWrap
                                x: 24; y: 16
                                width: bodyScroll.width - 48
                                spacing: 16

                                // Search Results
                                ColumnLayout {
                                    visible: root.query.trim().length > 0
                                    Layout.fillWidth: true; spacing: 12
                                    Text { text: "Search results (" + root.searchResults.length + ")"; font.family: Theme.fontFamily; font.pixelSize: Theme.sf(16); font.bold: true; color: Theme.foreground }
                                    EmptyState { visible: root.searchResults.length === 0; glyph: "search"; title: "No matching settings"; subtitle: "Try theme, material, brutalist, bar, sidebar, launcher, display, or audio" }
                                    SectionCard {
                                        visible: root.searchResults.length > 0
                                        Repeater {
                                            model: root.searchResults
                                            delegate: ColumnLayout {
                                                id: srWrap; required property var modelData; required property int index
                                                Layout.fillWidth: true; spacing: 8
                                                Divider { subtle: true; visible: index > 0 }
                                                Rectangle {
                                                    Layout.fillWidth: true; implicitHeight: 44; radius: Theme.controlRadius
                                                    color: srM.containsMouse ? Theme.alpha(Theme.foreground, 0.06) : "transparent"
                                                    RowLayout {
                                                        anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; spacing: 10
                                                        ColumnLayout {
                                                            Layout.fillWidth: true; spacing: 2
                                                            Text { Layout.fillWidth: true; text: srWrap.modelData.title; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeSmall; font.bold: true; color: Theme.foreground }
                                                            Text { Layout.fillWidth: true; text: srWrap.modelData.desc; elide: Text.ElideRight; font.family: Theme.fontFamily; font.pixelSize: Theme.sf(10); color: Theme.on_surface_variant }
                                                        }
                                                        Rectangle {
                                                            implicitWidth: tabTagTxt.implicitWidth + 14; implicitHeight: 20; radius: Theme.isExpressive ? 10 : Theme.radiusSm; color: Theme.primaryContainer
                                                            Text { id: tabTagTxt; anchors.centerIn: parent; text: srWrap.modelData.tab.toUpperCase(); font.family: Theme.fontFamily; font.pixelSize: Theme.sf(9); font.bold: true; color: Theme.onPrimaryContainer }
                                                        }
                                                        M3Icon { icon: "chevron_right"; size: Theme.sf(14); color: Theme.outline }
                                                    }
                                                    MouseArea { id: srM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.selectTab(srWrap.modelData.tab) }
                                                }
                                            }
                                        }
                                    }
                                }

                                SettingsAppearanceTab {
                                    visible: root.query.trim().length === 0 && root.activeTab === "appearance"
                                    onRequestClose: root.close()
                                }

                                SettingsBarTab {
                                    visible: root.query.trim().length === 0 && root.activeTab === "bar"
                                }

                                LauncherSettingsPanel {
                                    id: launcherPanel
                                    visible: root.query.trim().length === 0 && root.activeTab === "launcher"
                                    Layout.fillWidth: true
                                    showBack: false
                                    active: root.open && root.activeTab === "launcher"
                                    onPageChanged: bodyScroll.contentY = 0
                                }

                                SettingsGeneralTab {
                                    visible: root.query.trim().length === 0 && root.activeTab === "general"
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
