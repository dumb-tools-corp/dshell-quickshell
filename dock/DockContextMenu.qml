import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import ".."

// Supports app/file headers, multi-window quick focus rows, grouped dividers,
// destructive styling for Close actions, and smooth spatial spring entrance.
LazyLoader {
    id: menuLoader

    required property var dock
    active: !!dock && dock.contextMenuMode !== ""
    onActiveChanged: if (!active) Qt.callLater(gc)

    PanelWindow {
        id: contextMenuWin

        readonly property var dw: menuLoader.dock
        readonly property var entries: {
            const base = (dw && Array.isArray(dw.contextMenuEntries)) ? dw.contextMenuEntries.slice() : [];
            const item = (dw && dw.contextMenuMode === "item") ? dw.contextMenuItem : null;
            if (!item || item.kind !== "app") return base;
            const wins = Array.isArray(item.windows) ? item.windows : [];
            if (wins.length < 1) return base;
            const cls = String((wins[0] && (wins[0].className || wins[0].initialClass)) || item.appId || item.name || "").trim();
            if (!cls) return base;
            const exposeEntry = {
                label: "Show All Windows (Exposé)",
                icon: "gallery-horizontal",
                badge: String(wins.length),
                run: () => Quickshell.execDetached(["quickshell", "ipc", "call", "overview", "app", cls])
            };
            // Insert right after "New Window" if present, otherwise before the Pin/Close divider
            let insertAt = -1;
            for (let i = 0; i < base.length; i++) {
                if (base[i] && base[i].label === "New Window") {
                    insertAt = i + 1;
                    break;
                }
            }
            if (insertAt >= 0) {
                base.splice(insertAt, 0, exposeEntry);
            } else {
                base.unshift(exposeEntry);
            }
            return base;
        }
        readonly property string headerTitle: dw ? dw.contextMenuTitle : ""
        readonly property string headerSubtitle: dw ? dw.contextMenuSubtitle : ""
        readonly property string headerIconPath: dw ? dw.contextMenuIconPath : ""
        readonly property string headerGlyph: dw ? dw.contextMenuGlyph : "panel-bottom"
        readonly property bool hasHeader: headerTitle.length > 0

        screen: dw ? dw.screen : null
        anchors {
            top: dw ? dw.vertical : false
            bottom: dw ? !dw.vertical : true
            left: dw ? (!dw.vertical || dw.dockPosition === "left") : true
            right: dw ? (dw.vertical && dw.dockPosition === "right") : false
        }
        margins.left: {
            if (!dw) return 0;
            if (dw.vertical) {
                return (dw.dockPosition === "left")
                    ? (dw.windowOffset + dw.dockThickness + 10)
                    : 0;
            }
            const sw = dw.width > 0 ? dw.width : (screen ? screen.width : 0);
            const w = contextMenuWin.implicitWidth;
            const maxX = Math.max(8, sw - w - 8);
            return Math.round(Math.max(8, Math.min(maxX, dw.contextMenuX - w / 2)));
        }
        margins.right: (dw && dw.vertical && dw.dockPosition === "right")
            ? (dw.windowOffset + dw.dockThickness + 10)
            : 0
        margins.top: {
            if (!dw || !dw.vertical) return 0;
            const sh = screen ? screen.height : 0;
            const h = contextMenuWin.implicitHeight;
            const minY = dw.barTopClearance + 8;
            const maxY = Math.max(minY, sh - h - 8);
            return Math.round(Math.max(minY, Math.min(maxY, dw.contextMenuY + dw.barTopClearance - h / 2)));
        }
        margins.bottom: (dw && !dw.vertical)
            ? (dw.windowOffset + dw.dockThickness + 10)
            : 0

        readonly property real menuIconWidth: 16
        readonly property real fittedWidth: Math.ceil(
            Math.max(menuMetrics.widest + menuIconWidth + 44, headerTitle.length * 7.0 + 48)
        )
        readonly property real maxMenuWidth: screen ? Math.max(176, Math.min(280, screen.width - 16)) : 260
        implicitWidth: Math.min(maxMenuWidth, Math.max(168, fittedWidth))

        readonly property int rowHeight: 28
        readonly property int dividerHeight: 9
        readonly property int headerHeight: hasHeader ? 33 : 0
        readonly property int contentHeight: {
            let h = headerHeight;
            for (let i = 0; i < entries.length; i++) {
                const e = entries[i];
                h += (e && e.kind === "divider") ? dividerHeight : rowHeight;
                if (i + 1 < entries.length) h += 1;
            }
            return h;
        }
        implicitHeight: Math.min(screen ? Math.max(120, screen.height - 96) : 440, contentHeight + 8)
        property int selectedIndex: -1

        function moveSelection(delta) {
            const list = contextMenuWin.entries || [];
            const n = list.length;
            if (n === 0) return;
            let idx = contextMenuWin.selectedIndex;
            for (let step = 0; step < n; step++) {
                idx = (idx < 0) ? (delta > 0 ? 0 : n - 1) : ((idx + delta + n) % n);
                if (list[idx] && list[idx].kind !== "divider") {
                    contextMenuWin.selectedIndex = idx;
                    return;
                }
            }
        }

        function triggerSelected() {
            const list = contextMenuWin.entries || [];
            const idx = contextMenuWin.selectedIndex;
            if (idx < 0 || idx >= list.length) return;
            const act = list[idx];
            if (!act || act.kind === "divider") return;
            if (contextMenuWin.dw) contextMenuWin.dw.closeContextMenu();
            if (act.run) act.run();
        }

        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-dock-menu"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        mask: Region { item: menuCard }

        HyprlandFocusGrab {
            windows: contextMenuWin.dw ? [contextMenuWin, contextMenuWin.dw] : [contextMenuWin]
            active: contextMenuWin.visible && !!contextMenuWin.dw && contextMenuWin.dw.contextMenuMode !== ""
            onCleared: if (contextMenuWin.dw) contextMenuWin.dw.closeContextMenu()
        }

        FocusScope {
            id: menuKeyScope
            anchors.fill: parent
            focus: true
            Component.onCompleted: {
                Qt.callLater(() => menuKeyScope.forceActiveFocus());
                menuCard.entered = true;
            }
            Keys.onEscapePressed: (ev) => {
                ev.accepted = true;
                if (contextMenuWin.dw) contextMenuWin.dw.closeContextMenu();
            }
            Keys.onDownPressed: (ev) => { ev.accepted = true; contextMenuWin.moveSelection(1); }
            Keys.onUpPressed: (ev) => { ev.accepted = true; contextMenuWin.moveSelection(-1); }
            Keys.onReturnPressed: (ev) => { ev.accepted = true; contextMenuWin.triggerSelected(); }
            Keys.onEnterPressed: (ev) => { ev.accepted = true; contextMenuWin.triggerSelected(); }

            ContextMenuMetrics {
                id: menuMetrics
                labels: contextMenuWin.entries.map(a => String(a && a.label ? a.label : ""))
                pixelSize: Theme.fontSizeSmall
            }

            Rectangle {
                id: menuCard
                property bool entered: false
                anchors.fill: parent
                radius: Theme.dockPopupRadius
                color: Theme.surfaceContainer
                border.width: Theme.popupBorderWidth
                border.color: Theme.popupBorderColor
                clip: true

                opacity: entered ? 1.0 : 0.0
                scale: 1.0
                transformOrigin: {
                    if (!contextMenuWin.dw) return Item.Center;
                    if (contextMenuWin.dw.vertical) {
                        return contextMenuWin.dw.dockPosition === "left" ? Item.Left : Item.Right;
                    }
                    return Item.Bottom;
                }

                Behavior on opacity {
                    NumberAnimation {
                        duration: Theme.motionFastEffectsDuration
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on scale {
                    NumberAnimation {
                        duration: Theme.motionFastSpatialDuration
                        easing.type: Theme.motionSpatialEasing
                        easing.overshoot: Theme.motionFastOvershoot * 0.45
                    }
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 4
                    spacing: 1

                    // Compact OS menu header (app / file / dock title)
                    Item {
                        visible: contextMenuWin.hasHeader
                        Layout.fillWidth: true
                        Layout.preferredHeight: contextMenuWin.hasHeader ? 28 : 0

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 8

                            Item {
                                Layout.preferredWidth: 16
                                Layout.preferredHeight: 16

                                Image {
                                    id: hdrImg
                                    visible: status === Image.Ready && contextMenuWin.headerIconPath.length > 0
                                    anchors.fill: parent
                                    source: contextMenuWin.headerIconPath
                                    sourceSize: Qt.size(32, 32)
                                    fillMode: Image.PreserveAspectFit
                                    smooth: true
                                    asynchronous: true
                                }

                                BaseIcon {
                                    visible: hdrImg.status !== Image.Ready || contextMenuWin.headerIconPath.length === 0
                                    anchors.centerIn: parent
                                    icon: contextMenuWin.headerGlyph
                                    size: Theme.sf(14)
                                    color: Theme.fg2
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: contextMenuWin.headerTitle
                                elide: Text.ElideRight
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.weight: Font.DemiBold
                                color: Theme.fg1
                            }

                            Rectangle {
                                visible: contextMenuWin.headerSubtitle.length > 0
                                implicitWidth: hdrSub.implicitWidth + 8
                                implicitHeight: 16
                                radius: Theme.dockPillRadius
                                color: Theme.alpha(Theme.fg1, Theme.isDark ? 0.08 : 0.06)

                                Text {
                                    id: hdrSub
                                    anchors.centerIn: parent
                                    text: contextMenuWin.headerSubtitle
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(9)
                                    font.weight: Font.Medium
                                    color: Theme.fg3
                                }
                            }
                        }
                    }

                    Rectangle {
                        visible: contextMenuWin.hasHeader
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        Layout.topMargin: 2
                        Layout.bottomMargin: 2
                        color: Theme.alpha(Theme.fg1, Theme.isDark ? 0.09 : 0.08)
                    }

                    ListView {
                        id: menuList
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: 1
                        boundsBehavior: Flickable.StopAtBounds
                        model: contextMenuWin.entries

                        delegate: Item {
                            id: entryWrap
                            required property var modelData
                            required property int index
                            readonly property bool isDiv: !modelData || modelData.kind === "divider"
                            readonly property bool isDanger: !isDiv && !!modelData.danger
                            readonly property bool isChecked: !isDiv && !!modelData.checked
                            readonly property bool isHighlighted: !isDiv && (rowMouse.containsMouse || contextMenuWin.selectedIndex === index)
                            readonly property string badgeText: (!isDiv && modelData.badge) ? String(modelData.badge) : ""

                            width: menuList.width
                            height: isDiv ? contextMenuWin.dividerHeight : contextMenuWin.rowHeight

                            // Hairline separator
                            Rectangle {
                                visible: entryWrap.isDiv
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                anchors.right: parent.right
                                height: 1
                                color: Theme.alpha(Theme.fg1, Theme.isDark ? 0.09 : 0.08)
                            }

                            // Action row entry
                            Rectangle {
                                visible: !entryWrap.isDiv
                                anchors.fill: parent
                                radius: Theme.dockControlRadius
                                color: {
                                    if (rowMouse.pressed) {
                                        return entryWrap.isDanger
                                            ? Theme.alpha(Theme.error, Theme.isDark ? 0.22 : 0.16)
                                            : Theme.subtleBgPressed;
                                    }
                                    if (entryWrap.isHighlighted) {
                                        return entryWrap.isDanger
                                            ? Theme.alpha(Theme.error, Theme.isDark ? 0.14 : 0.10)
                                            : Theme.subtleBgHover;
                                    }
                                    return "transparent";
                                }

                                Behavior on color { ColorAnimation { duration: Theme.durationUltraFast } }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 8
                                    spacing: 8

                                    BaseIcon {
                                        Layout.preferredWidth: contextMenuWin.menuIconWidth
                                        icon: (entryWrap.modelData && entryWrap.modelData.icon) ? String(entryWrap.modelData.icon) : "external-link"
                                        size: Theme.sf(14)
                                        color: entryWrap.isDanger
                                            ? Theme.error
                                            : (entryWrap.isChecked
                                                ? Theme.compoundBrandFg
                                                : (entryWrap.isHighlighted ? Theme.fg1 : Theme.fg2))
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: (entryWrap.modelData && entryWrap.modelData.label) ? String(entryWrap.modelData.label) : ""
                                        elide: Text.ElideRight
                                        color: entryWrap.isDanger
                                            ? Theme.error
                                            : (entryWrap.isHighlighted || entryWrap.isChecked ? Theme.fg1 : Theme.fg2)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSmall
                                        font.weight: entryWrap.isChecked ? Font.DemiBold : Font.Normal
                                    }

                                    Rectangle {
                                        visible: entryWrap.badgeText.length > 0
                                        implicitWidth: badgeLbl.implicitWidth + 8
                                        implicitHeight: 16
                                        radius: Theme.dockControlRadius
                                        color: entryWrap.isChecked ? Theme.brandBg : Theme.alpha(Theme.fg1, Theme.isDark ? 0.08 : 0.06)

                                        Text {
                                            id: badgeLbl
                                            anchors.centerIn: parent
                                            text: entryWrap.badgeText
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.sf(9)
                                            font.weight: Font.Medium
                                            color: entryWrap.isChecked ? Theme.fgOnBrand : Theme.fg3
                                        }
                                    }

                                    BaseIcon {
                                        visible: entryWrap.isChecked && entryWrap.badgeText.length === 0
                                        icon: "check"
                                        size: Theme.sf(13)
                                        color: Theme.compoundBrandFg
                                    }
                                }

                                MouseArea {
                                    id: rowMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: contextMenuWin.selectedIndex = entryWrap.index
                                    onExited: if (contextMenuWin.selectedIndex === entryWrap.index) contextMenuWin.selectedIndex = -1
                                    onClicked: {
                                        const act = entryWrap.modelData;
                                        if (contextMenuWin.dw) contextMenuWin.dw.closeContextMenu();
                                        if (act && act.run) act.run();
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
