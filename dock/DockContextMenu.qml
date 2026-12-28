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
                icon: "view_carousel",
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
        readonly property string headerGlyph: dw ? dw.contextMenuGlyph : "dock_to_bottom"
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

        readonly property real menuIconWidth: Math.max(20, Math.ceil(Theme.sf(14) * 1.25))
        readonly property real fittedWidth: Math.ceil(
            Math.max(menuMetrics.widest + menuIconWidth + 56, headerTitle.length * 7.2 + 56)
        )
        readonly property real maxMenuWidth: screen ? Math.max(180, Math.min(300, screen.width - 16)) : 280
        implicitWidth: Math.min(maxMenuWidth, Math.max(176, fittedWidth))

        readonly property int rowHeight: 34
        readonly property int dividerHeight: 9
        readonly property int headerHeight: hasHeader ? 42 : 0
        readonly property int contentHeight: {
            let h = headerHeight;
            for (let i = 0; i < entries.length; i++) {
                const e = entries[i];
                h += (e && e.kind === "divider") ? dividerHeight : rowHeight;
                if (i + 1 < entries.length) h += 2;
            }
            return h;
        }
        implicitHeight: Math.min(screen ? Math.max(140, screen.height - 96) : 460, contentHeight + 16)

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

            ContextMenuMetrics {
                id: menuMetrics
                labels: contextMenuWin.entries.map(a => String(a && a.label ? a.label : ""))
                pixelSize: Theme.fontSizeSmall
            }

            Rectangle {
                id: menuCard
                property bool entered: false
                anchors.fill: parent
                radius: 0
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
                    anchors.margins: 8
                    spacing: 2

                    // Menu header (app / file / dock title)
                    Item {
                        visible: contextMenuWin.hasHeader
                        Layout.fillWidth: true
                        Layout.preferredHeight: contextMenuWin.hasHeader ? 36 : 0

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 8

                            Item {
                                Layout.preferredWidth: 20
                                Layout.preferredHeight: 20

                                Image {
                                    id: hdrImg
                                    visible: status === Image.Ready && contextMenuWin.headerIconPath.length > 0
                                    anchors.fill: parent
                                    source: contextMenuWin.headerIconPath
                                    sourceSize: Qt.size(40, 40)
                                    fillMode: Image.PreserveAspectFit
                                    smooth: true
                                    asynchronous: true
                                }

                                M3Icon {
                                    visible: hdrImg.status !== Image.Ready || contextMenuWin.headerIconPath.length === 0
                                    anchors.centerIn: parent
                                    icon: contextMenuWin.headerGlyph
                                    size: Theme.sf(15)
                                    color: Theme.primary
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: contextMenuWin.headerTitle
                                elide: Text.ElideRight
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.bold: true
                                color: Theme.foreground
                            }

                            Rectangle {
                                visible: contextMenuWin.headerSubtitle.length > 0
                                implicitWidth: hdrSub.implicitWidth + 10
                                implicitHeight: 18
                                radius: Theme.radiusPill
                                color: Theme.surfaceContainerHighest

                                Text {
                                    id: hdrSub
                                    anchors.centerIn: parent
                                    text: contextMenuWin.headerSubtitle
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.sf(8)
                                    font.weight: Font.DemiBold
                                    color: Theme.on_surface_variant
                                }
                            }
                        }
                    }

                    Rectangle {
                        visible: contextMenuWin.hasHeader
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        Layout.leftMargin: 6
                        Layout.rightMargin: 6
                        Layout.bottomMargin: 3
                        color: Theme.alpha(Theme.outline_variant, 0.7)
                    }

                    ListView {
                        id: menuList
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: 2
                        boundsBehavior: Flickable.StopAtBounds
                        model: contextMenuWin.entries

                        delegate: Item {
                            id: entryWrap
                            required property var modelData
                            readonly property bool isDiv: !modelData || modelData.kind === "divider"
                            readonly property bool isDanger: !isDiv && !!modelData.danger
                            readonly property bool isChecked: !isDiv && !!modelData.checked
                            readonly property string badgeText: (!isDiv && modelData.badge) ? String(modelData.badge) : ""

                            width: menuList.width
                            height: isDiv ? contextMenuWin.dividerHeight : contextMenuWin.rowHeight

                            // Divider entry
                            Rectangle {
                                visible: entryWrap.isDiv
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                height: 1
                                color: Theme.alpha(Theme.outline_variant, 0.65)
                            }

                            // Action row entry
                            Rectangle {
                                visible: !entryWrap.isDiv
                                anchors.fill: parent
                                radius: rowMouse.pressed ? Theme.pressMorphRadius : Theme.controlRadius
                                color: {
                                    if (rowMouse.containsMouse) {
                                        if (entryWrap.isDanger) return Theme.alpha(Theme.error, Theme.isDark ? 0.20 : 0.14);
                                        return Theme.primaryContainer;
                                    }
                                    return entryWrap.isChecked
                                        ? Theme.alpha(Theme.primaryContainer, 0.45)
                                        : "transparent";
                                }

                                Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
                                Behavior on radius {
                                    NumberAnimation {
                                        duration: Theme.motionFastSpatialDuration
                                        easing.type: Theme.motionSpatialEasing
                                        easing.overshoot: Theme.motionFastOvershoot * 0.4
                                    }
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 8

                                    M3Icon {
                                        Layout.preferredWidth: contextMenuWin.menuIconWidth
                                        icon: (entryWrap.modelData && entryWrap.modelData.icon) ? String(entryWrap.modelData.icon) : "open_in_new"
                                        size: Theme.sf(14)
                                        filled: entryWrap.isChecked
                                        color: entryWrap.isDanger
                                            ? Theme.error
                                            : (rowMouse.containsMouse || entryWrap.isChecked ? Theme.primary : Theme.on_surface_variant)
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: (entryWrap.modelData && entryWrap.modelData.label) ? String(entryWrap.modelData.label) : ""
                                        elide: Text.ElideRight
                                        color: entryWrap.isDanger
                                            ? Theme.error
                                            : (rowMouse.containsMouse ? Theme.on_primary_container : Theme.foreground)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSmall
                                        font.weight: entryWrap.isChecked ? Font.DemiBold : Font.Normal
                                    }

                                    Rectangle {
                                        visible: entryWrap.badgeText.length > 0
                                        implicitWidth: badgeLbl.implicitWidth + 8
                                        implicitHeight: 16
                                        radius: Theme.shapeExtraSmall
                                        color: entryWrap.isChecked ? Theme.primary : Theme.surfaceContainerHighest

                                        Text {
                                            id: badgeLbl
                                            anchors.centerIn: parent
                                            text: entryWrap.badgeText
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.sf(8)
                                            font.bold: true
                                            color: entryWrap.isChecked ? Theme.on_primary : Theme.on_surface_variant
                                        }
                                    }

                                    M3Icon {
                                        visible: entryWrap.isChecked && entryWrap.badgeText.length === 0
                                        icon: "check"
                                        size: Theme.sf(13)
                                        color: Theme.primary
                                    }
                                }

                                MouseArea {
                                    id: rowMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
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
