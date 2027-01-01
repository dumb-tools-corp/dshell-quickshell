import QtQuick
import Quickshell
import "DockProjection.js" as Projection
import ".."

// Dock slot delegate: Brutalist 0px square app/file icon tile.
// Features:
// - Clean breathable icon framing (no noisy boxes around idle pinned apps)
// - Outer-edge focused bar, running pip, multi-window dual pips, and minimized indicator
// - Peek 1-9 shortcut badge
// - Scroll-wheel window cycling for running apps
// Note: NO anchors.* on the root Item so Row and Column layouts never warn.
Item {
    id: slot

    required property string key
    required property var dock
    required property Item stripContainer

    readonly property bool softwareRendering: dock ? dock.softwareRendering : false

    readonly property var itemData: {
        if (!dock) return ({ kind: "divider" });
        const _r = dock._dockDataRev;
        return (dock._dockItemMap && dock._dockItemMap[slot.key]) || dock._emptyDockItem;
    }
    readonly property bool isDivider: !itemData || itemData.kind === "divider"
    readonly property int slotNumber: (!isDivider && itemData && itemData.slotNumber) ? Number(itemData.slotNumber) : 0
    readonly property string slotBadgeText: Projection.slotNumberToLabel(slotNumber)
    readonly property bool isRunning: !isDivider && !!itemData.running
    readonly property bool isFocused: !isDivider && !!itemData.focused
    readonly property int winCount: (!isDivider && itemData && Array.isArray(itemData.windows)) ? itemData.windows.length : 0
    readonly property bool allMinimized: isRunning && winCount > 0 && itemData.windows.every(w => w && w.minimized)
    readonly property bool isDraggingThis: !isDivider
        && dock
        && dock.draggingIndex === itemData.pinnedIndex
        && dock.draggingKind === itemData.kind

    // Uniform icon tile sizing (no grow-on-hover magnification)
    readonly property real targetSize: {
        if (!dock) return 40;
        if (isDivider) return dock.edgeToEdge ? 12 : 10;
        return dock.tileSize;
    }
    // Deterministic hit-testing from dock's HoverHandler pointer coordinates so moving quickly
    // or switching windows on Wayland can never leave a stale MouseArea.containsMouse preview stuck.
    readonly property bool isHovered: {
        if (isDivider || !dock || !dock.pointerInside || !dock.contentItem) return false;
        const px = dock.pointerX;
        const py = dock.pointerY;
        if (px < 0 || py < 0) return false;
        const pt = slot.mapToItem(dock.contentItem, 0, 0);
        return px >= pt.x && px < (pt.x + slot.width) && py >= pt.y && py < (pt.y + slot.height);
    }
    readonly property bool isPressed: !isDivider && slotMouse.pressed
    readonly property real animatedSize: targetSize

    // Launch / minimize arrival bounce pulse
    property real launchBounce: 0.0
    function pulseSlot() {
        if (!Config.reducedMotion) launchAnim.restart();
    }
    SequentialAnimation {
        id: launchAnim
        NumberAnimation {
            target: slot
            property: "launchBounce"
            to: 1.0
            duration: Config.reducedMotion ? 0 : 120
            easing.type: Easing.OutQuad
        }
        NumberAnimation {
            target: slot
            property: "launchBounce"
            to: 0.0
            duration: Config.reducedMotion ? 0 : 220
            easing.type: Theme.motionSpatialEasing
            easing.overshoot: Theme.motionFastOvershoot
        }
    }

    function updateSharedTooltip() {
        if (!dock || isDivider) return;
        if (isHovered && dock.draggingIndex < 0) {
            const pt = slot.mapToItem(dock.contentItem, slot.width * 0.5, slot.height * 0.5);
            dock.setHoveredTip({
                key: slot.key,
                kind: slot.itemData.kind,
                appId: slot.itemData.appId || "",
                name: slot.itemData.name,
                icon: slot.itemData.icon || "",
                subtitle: "",
                windows: slot.itemData.windows || [],
                running: slot.isRunning,
                focused: slot.isFocused,
                axisPos: dock.vertical ? pt.y : pt.x,
                anchorX: pt.x,
                anchorY: pt.y
            });
        } else {
            dock.clearHoveredTip(slot.key);
        }
    }

    function _urlsToLocalPaths(urls) {
        const out = [];
        if (!urls || urls.length === 0) return out;
        for (let i = 0; i < urls.length; i++) {
            let s = String(urls[i] || "").trim();
            if (!s) continue;
            if (s.startsWith("file://")) {
                const raw = s.slice(7);
                try { s = decodeURIComponent(raw); } catch (e) { s = raw; }
            }
            if (s.length > 0 && out.indexOf(s) < 0) out.push(s);
        }
        return out;
    }

    function _launchWithDroppedPaths(paths) {
        if (!paths || paths.length === 0) return;
        const item = slot.itemData;
        if (!item || item.kind === "divider") return;

        const entry = item.entry || (slot.dock ? slot.dock.resolveEntry(item.appId) : null);
        const rawCmd = (entry && entry.command && entry.command.length > 0)
            ? Array.from(entry.command)
            : null;

        if (rawCmd && slot.dock) {
            const built = [];
            let injected = false;
            for (let i = 0; i < rawCmd.length; i++) {
                const tok = String(rawCmd[i] || "");
                if (tok === "%f" || tok === "%u") {
                    built.push(paths[0]);
                    injected = true;
                } else if (tok === "%F" || tok === "%U") {
                    for (let j = 0; j < paths.length; j++) built.push(paths[j]);
                    injected = true;
                } else if (tok === "%i" || tok === "%c" || tok === "%k" || tok === "@@" || tok === "@@u") {
                    continue;
                } else {
                    built.push(tok);
                }
            }
            if (!injected) {
                for (let j = 0; j < paths.length; j++) built.push(paths[j]);
            }
            slot.dock.spawnScoped(
                entry.runInTerminal ? slot.dock.terminalExecArgs(built) : built,
                entry.workingDirectory || ""
            );
            return;
        }

        const appId = String(item.appId || "").trim();
        if (appId.length > 0 && slot.dock) {
            slot.dock.spawnScoped(["gtk-launch", appId].concat(paths));
            return;
        }

        for (let i = 0; i < paths.length; i++) {
            Quickshell.execDetached(["xdg-open", paths[i]]);
        }
    }

    Timer {
        id: dndDwellTimer
        interval: 650
        repeat: false
        onTriggered: {
            if (!dndDropArea.containsDrag || !slot.dock || !slot.isRunning) return;
            const wins = slot.itemData && Array.isArray(slot.itemData.windows) ? slot.itemData.windows : [];
            if (wins.length > 0 && wins[0] && wins[0].address) {
                slot.dock.focusWindowAddr(wins[0].address, !!wins[0].minimized);
            } else {
                slot.dock.activateItem(slot.itemData, false);
            }
        }
    }

    onIsHoveredChanged: updateSharedTooltip()
    onItemDataChanged: if (isHovered) updateSharedTooltip()

    width: dock && dock.vertical
        ? (isDivider ? dock.tileSize : animatedSize)
        : animatedSize
    height: dock && dock.vertical
        ? animatedSize
        : (isDivider ? dock.tileSize : animatedSize)

    // Edge alignment via x/y (safe inside Row and Column)
    x: dock && dock.vertical
        ? (dock.dockPosition === "left" ? 0 : (stripContainer.width - width))
        : 0
    y: dock && dock.vertical
        ? 0
        : (stripContainer.height - height)

    // Crisp 1px divider
    Rectangle {
        visible: slot.isDivider
        anchors.centerIn: parent
        width: (slot.dock && slot.dock.vertical) ? Math.max(16, slot.dock.tileSize - 16) : 1
        height: (slot.dock && slot.dock.vertical) ? 1 : Math.max(16, slot.dock.tileSize - 16)
        radius: Theme.dockControlRadius
        color: Theme.outline_variant
    }

    // Drag-to-reorder drop indicator bar
    Rectangle {
        visible: !slot.isDivider
            && slot.dock
            && slot.itemData.pinned
            && slot.dock.draggingIndex >= 0
            && slot.dock.draggingKind === slot.itemData.kind
            && slot.dock.dragTargetIndex === slot.itemData.pinnedIndex
            && slot.dock.draggingIndex !== slot.itemData.pinnedIndex
        x: (slot.dock && slot.dock.vertical)
            ? 4
            : ((slot.dock && slot.dock.dragTargetIndex < slot.dock.draggingIndex) ? -3 : (parent.width + 1))
        y: (slot.dock && slot.dock.vertical)
            ? ((slot.dock && slot.dock.dragTargetIndex < slot.dock.draggingIndex) ? -3 : (parent.height + 1))
            : 4
        width: (slot.dock && slot.dock.vertical) ? (parent.width - 8) : 3
        height: (slot.dock && slot.dock.vertical) ? 3 : (parent.height - 8)
        radius: Theme.dockPillRadius
        color: Theme.primary
        z: 20
    }

    // Material 3 Expressive / Brutalist icon tile
    Rectangle {
        id: iconTile
        visible: !slot.isDivider
        anchors.centerIn: parent
        width: Math.max(24, parent.width - 2)
        height: Math.max(24, parent.height - 2)

        readonly property bool hasLoadedIcon: slotIconImg.status === Image.Ready || thumbSourceImg.status === Image.Ready
        readonly property bool isEdgeToEdgeThumb: !slot.isDivider
            && slot.dock
            && slot.itemData.kind === "file"
            && !slot.dock.isFolderPath(slot.itemData.path)
            && (slot.dock.isImageFile(slot.itemData.path)
                || !!(slot.dock.fileThumbCache && slot.dock.fileThumbCache[slot.itemData.path]))

        radius: Theme.dockControlRadius

        // Container hierarchy (highlight active & opened/running icons when dockShowActiveBox is enabled)
        color: {
            if (dndDropArea.containsDrag) {
                return Theme.mix(Theme.surfaceContainerHigh, Theme.primary, Theme.isDark ? 0.34 : 0.24);
            }
            if (Config.dockShowActiveBox && slot.isFocused) {
                return Theme.mix(Theme.surfaceContainerHigh, Theme.primary, Theme.isDark ? 0.28 : 0.20);
            }
            if (Config.dockShowActiveBox && slot.isRunning) {
                return Theme.surfaceContainerHigh;
            }
            if (!hasLoadedIcon) {
                return Theme.secondaryContainer;
            }
            if (slot.isHovered) {
                return Theme.surfaceContainerHigh;
            }
            return "transparent";
        }

        border.width: {
            if (dndDropArea.containsDrag) return 2;
            if (Config.highContrast) return ((Config.dockShowActiveBox && (slot.isFocused || slot.isRunning)) || slot.isHovered) ? 2 : 0;
            return ((Config.dockShowActiveBox && (slot.isFocused || slot.isRunning)) || slot.isHovered || !hasLoadedIcon) ? 1 : 0;
        }
        border.color: {
            if (dndDropArea.containsDrag) return Theme.primary;
            if (Config.dockShowActiveBox && slot.isFocused) return Theme.primary;
            if (slot.isHovered) return Theme.outline;
            return Theme.outline_variant;
        }

        opacity: slot.isDraggingThis ? 0.5 : (slot.allMinimized && !slot.isHovered ? 0.72 : 1.0)

        scale: slot.isPressed
            ? 0.90
            : (dndDropArea.containsDrag
                ? 1.08
                : (slot.isHovered && !Config.reducedMotion ? 1.06 : 1.0))

        property real liftOffset: Config.reducedMotion
            ? 0.0
            : ((dndDropArea.containsDrag ? 3.5 : (slot.isHovered ? 2.5 : 0.0)) + (slot.launchBounce * 4.5))

        Behavior on liftOffset {
            enabled: !Config.reducedMotion
            SpringAnimation {
                spring: 4.5
                damping: 0.36
                epsilon: 0.05
            }
        }

        // Subtle directional hover/drag lift & launch bounce away from screen edge
        transform: Translate {
            x: (slot.dock && slot.dock.vertical)
                ? (slot.dock.dockPosition === "left" ? iconTile.liftOffset : -iconTile.liftOffset)
                : 0
            y: (slot.dock && !slot.dock.vertical) ? -iconTile.liftOffset : 0
        }

        Behavior on scale {
            enabled: !Config.reducedMotion
            SpringAnimation {
                spring: 4.4
                damping: 0.35
                epsilon: 0.002
            }
        }
        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
        Behavior on border.color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
        Behavior on opacity { NumberAnimation { duration: Theme.motionFastEffectsDuration } }

        // M3 State Layer overlay
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: Theme.stateLayer(
                slot.isFocused ? Theme.on_primary_container : Theme.foreground,
                slot.isHovered,
                slot.isPressed,
                false
            )
            Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
        }

        // Crisp adaptive app icon (supports unified square/rounded/squircle/circle/original shape)
        AppIcon {
            id: slotIconImg
            visible: !slot.isDivider && status === Image.Ready && !iconTile.isEdgeToEdgeThumb
            anchors.centerIn: parent
            width: Math.max(20, parent.width * 0.80)
            height: Math.max(20, parent.height * 0.80)
            size: Math.round(slot.dock ? slot.dock.maxTileSize : 56)
            source: slot.isDivider ? "" : slot.itemData.icon
        }

        // Pinned file/image thumbnail (crisp 0px brutalist crop)
        Image {
            id: thumbSourceImg
            visible: iconTile.isEdgeToEdgeThumb
            anchors.fill: parent
            anchors.margins: 1
            source: iconTile.isEdgeToEdgeThumb ? slot.itemData.icon : ""
            sourceSize: Qt.size(
                (slot.dock ? slot.dock.maxTileSize : 56) * 2,
                (slot.dock ? slot.dock.maxTileSize : 56) * 2
            )
            fillMode: Image.PreserveAspectCrop
            smooth: true
            mipmap: true
            asynchronous: true
        }

        // File fallback icon
        BaseIcon {
            visible: !slot.isDivider && slotIconImg.status !== Image.Ready && thumbSourceImg.status !== Image.Ready && slot.itemData.kind === "file"
            anchors.centerIn: parent
            icon: (!slot.isDivider && slot.itemData.fallbackGlyph) ? slot.itemData.fallbackGlyph : "file-text"
            size: Math.round(parent.width * 0.50)
            color: slot.isFocused ? Theme.on_primary_container : Theme.on_secondary_container
        }

        // App monogram fallback
        Text {
            visible: !slot.isDivider && slotIconImg.status !== Image.Ready && slot.itemData.kind !== "file"
            anchors.centerIn: parent
            text: (slot.isDivider || !slot.itemData.name) ? "" : slot.itemData.name.charAt(0).toUpperCase()
            font.family: Theme.fontFamily
            font.pixelSize: Math.round(parent.width * 0.42)
            font.bold: true
            color: slot.isFocused ? Theme.on_primary_container : Theme.on_secondary_container
        }

        // Peek keyboard shortcut badge (1-9)
        Rectangle {
            id: peekBadge
            readonly property bool showBadge: !slot.isDivider
                && !!slot.dock
                && slot.dock.peekActive
                && slot.slotBadgeText.length > 0
            visible: opacity > 0.01
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: -2
            width: 16
            height: 16
            radius: Theme.radiusPill
            color: Theme.primary
            border.width: 1
            border.color: Theme.surfaceContainerLow
            opacity: showBadge ? 1.0 : 0.0
            scale: showBadge ? 1.0 : 0.55
            z: 15

            Behavior on opacity { NumberAnimation { duration: Theme.motionFastEffectsDuration } }
            Behavior on scale {
                NumberAnimation {
                    duration: Theme.motionFastSpatialDuration
                    easing.type: Theme.motionSpatialEasing
                    easing.overshoot: Theme.motionFastOvershoot
                }
            }

            Text {
                anchors.centerIn: parent
                text: slot.slotBadgeText
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(9)
                font.bold: true
                color: Theme.on_primary
            }
        }
    }

    // Running / focused / multi-window indicator:
    // - Vertical docks: vertical pill on the left side of the icon
    // - Horizontal docks (Bottom): horizontal pill at the bottom of the icon
    Item {
        id: indicatorHost
        visible: slot.isRunning
        readonly property bool vert: !!(slot.dock && slot.dock.vertical)
        readonly property int thick: 2
        readonly property bool dualPip: !slot.isFocused && slot.winCount > 1
        readonly property int span: slot.isFocused ? 20 : (dualPip ? 12 : 6)

        width: vert ? thick : span
        height: vert ? span : thick

        x: vert ? -5 : Math.round((parent.width - width) / 2)
        y: vert ? Math.round((parent.height - height) / 2) : (parent.height + 2)

        Behavior on width {
            NumberAnimation {
                duration: Theme.motionFastSpatialDuration
                easing.type: Theme.motionSpatialEasing
                easing.overshoot: Theme.motionFastOvershoot * 0.5
            }
        }
        Behavior on height {
            NumberAnimation {
                duration: Theme.motionFastSpatialDuration
                easing.type: Theme.motionSpatialEasing
                easing.overshoot: Theme.motionFastOvershoot * 0.5
            }
        }

        // Single pill / dot (focused OR 1-window running)
        Rectangle {
            visible: !indicatorHost.dualPip
            anchors.fill: parent
            radius: Theme.radiusPill
            color: slot.isFocused
                ? Theme.primary
                : (slot.allMinimized ? "transparent" : Theme.alpha(Theme.foreground, 0.58))
            border.width: (!slot.isFocused && slot.allMinimized) ? 1 : 0
            border.color: Theme.alpha(Theme.foreground, 0.55)
            Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }
        }

        // Dual pip indicator for multi-window unfocused apps
        Rectangle {
            visible: indicatorHost.dualPip
            x: 0
            y: 0
            width: indicatorHost.vert ? indicatorHost.thick : 5
            height: indicatorHost.vert ? 5 : indicatorHost.thick
            radius: Theme.radiusPill
            color: slot.allMinimized ? Theme.alpha(Theme.outline, 0.7) : Theme.alpha(Theme.foreground, 0.65)
        }
        Rectangle {
            visible: indicatorHost.dualPip
            x: indicatorHost.vert ? 0 : 7
            y: indicatorHost.vert ? 7 : 0
            width: indicatorHost.vert ? indicatorHost.thick : 5
            height: indicatorHost.vert ? 5 : indicatorHost.thick
            radius: Theme.radiusPill
            color: slot.allMinimized ? Theme.alpha(Theme.outline, 0.7) : Theme.alpha(Theme.foreground, 0.65)
        }
    }

    DropArea {
        id: dndDropArea
        anchors.fill: parent
        z: 30
        enabled: !slot.isDivider && slot.itemData.kind === "app"
        keys: ["text/uri-list"]

        onEntered: (drag) => {
            if (drag.hasUrls) {
                drag.acceptProposedAction();
                if (slot.isRunning) dndDwellTimer.restart();
            } else {
                drag.accepted = false;
            }
        }
        onExited: dndDwellTimer.stop()
        onDropped: (drop) => {
            dndDwellTimer.stop();
            if (!drop.hasUrls || !drop.urls || drop.urls.length === 0) return;
            const paths = slot._urlsToLocalPaths(drop.urls);
            if (paths.length === 0) return;
            drop.acceptProposedAction();
            launchAnim.restart();
            slot._launchWithDroppedPaths(paths);
        }
    }

    MouseArea {
        id: slotMouse
        enabled: !slot.isDivider
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: (slot.dock && slot.dock.draggingIndex >= 0) ? Qt.ClosedHandCursor : Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        property real pressPos: 0
        property bool didDrag: false

        onPressed: (mouse) => {
            if (mouse.button === Qt.LeftButton && slot.itemData.pinned && slot.dock) {
                pressPos = slot.dock.vertical ? mouse.y : mouse.x;
                didDrag = false;
            }
        }

        onPositionChanged: (mouse) => {
            if (!slot.dock || !(mouse.buttons & Qt.LeftButton) || !slot.itemData.pinned) return;
            const curPos = slot.dock.vertical ? mouse.y : mouse.x;
            if (!didDrag && Math.abs(curPos - pressPos) > 8) {
                didDrag = true;
                slot.dock.clearHoveredTipImmediate();
                slot.dock.draggingKind = slot.itemData.kind;
                slot.dock.draggingIndex = slot.itemData.pinnedIndex;
                slot.dock.dragTargetIndex = slot.itemData.pinnedIndex;
            }
            if (didDrag) {
                const container = slot.stripContainer;
                const pt = slotMouse.mapToItem(container, mouse.x, mouse.y);
                let bestIdx = slot.dock.draggingIndex;
                let bestDist = 1e9;
                for (let i = 0; i < container.children.length; i++) {
                    const child = container.children[i];
                    if (!child || !child.itemData || !child.itemData.pinned) continue;
                    if (child.itemData.kind !== slot.dock.draggingKind) continue;
                    const cc = slot.dock.vertical
                        ? (child.y + child.height * 0.5)
                        : (child.x + child.width * 0.5);
                    const d = Math.abs((slot.dock.vertical ? pt.y : pt.x) - cc);
                    if (d < bestDist) {
                        bestDist = d;
                        bestIdx = child.itemData.pinnedIndex;
                    }
                }
                slot.dock.dragTargetIndex = bestIdx;
            }
        }

        onReleased: {
            if (didDrag && slot.dock) {
                const k = slot.dock.draggingKind;
                const from = slot.dock.draggingIndex;
                const to = slot.dock.dragTargetIndex;
                slot.dock.draggingKind = "";
                slot.dock.draggingIndex = -1;
                slot.dock.dragTargetIndex = -1;
                slot.dock.movePinnedItem(k, from, to);
            }
        }

        onCanceled: {
            if (didDrag && slot.dock) {
                didDrag = false;
                slot.dock.draggingKind = "";
                slot.dock.draggingIndex = -1;
                slot.dock.dragTargetIndex = -1;
            }
        }

        onWheel: (wheel) => {
            if (!slot.dock || !slot.isRunning || slot.winCount < 2) {
                wheel.accepted = false;
                return;
            }
            wheel.accepted = true;
            const dir = wheel.angleDelta.y < 0 ? 1 : -1;
            slot.dock.cycleAppWindow(slot.itemData, dir);
        }

        onClicked: (mouse) => {
            if (!slot.dock) return;
            if (didDrag) { didDrag = false; return; }
            slot.dock.clearHoveredTipImmediate();
            if (mouse.button === Qt.RightButton) {
                const pt = slot.mapToItem(null, slot.width * 0.5, slot.height * 0.5);
                slot.dock.openItemContextMenu(slot.itemData, pt.x, pt.y);
            } else if (mouse.button === Qt.MiddleButton) {
                slot.dock.closeContextMenu();
                launchAnim.restart();
                slot.dock.launchApp(slot.itemData);
            } else {
                slot.dock.closeContextMenu();
                if (!slot.isRunning) launchAnim.restart();
                slot.dock.activateItem(slot.itemData, false);
            }
        }
    }
}
