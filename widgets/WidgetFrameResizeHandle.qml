import QtQuick
import ".."

// Bottom-right interactive resize grip handle for desktop WidgetFrame.
Item {
    id: resizeHandle

    required property var frame

    width: 18
    height: 18

    Canvas {
        id: gripCanvas
        anchors.fill: parent
        opacity: (resizeHandle.frame.hovered || resizeHandle.frame.resizing) ? 0.9 : 0.25
        Behavior on opacity { NumberAnimation { duration: 120 } }
        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            ctx.strokeStyle = resizeHandle.frame.resizing ? String(Theme.primary) : String(Theme.outline);
            ctx.lineWidth = 1.4;
            ctx.beginPath();
            ctx.moveTo(width - 4, height - 10);
            ctx.lineTo(width - 10, height - 4);
            ctx.moveTo(width - 4, height - 6);
            ctx.lineTo(width - 6, height - 4);
            ctx.stroke();
        }
        Connections {
            target: resizeHandle.frame
            function onResizingChanged() { gripCanvas.requestPaint(); }
        }
    }

    MouseArea {
        anchors.fill: parent
        preventStealing: true
        cursorShape: Qt.SizeFDiagCursor
        property real startGlobalX: 0
        property real startGlobalY: 0
        property real startW: 0
        property real startH: 0
        property bool resized: false

        onPressed: (mouse) => {
            const f = resizeHandle.frame;
            f.activated();
            f.resizing = true;
            resized = false;
            const pt = mapToItem(f.parent, mouse.x, mouse.y);
            startGlobalX = pt.x;
            startGlobalY = pt.y;
            startW = f.width;
            startH = f.height;
        }
        onPositionChanged: (mouse) => {
            const f = resizeHandle.frame;
            if (!f.resizing) return;
            const pt = mapToItem(f.parent, mouse.x, mouse.y);
            const dx = pt.x - startGlobalX;
            const dy = pt.y - startGlobalY;
            const effMinW = Math.max(180, f.minWidth);
            const effMinH = Math.max(104, f.minHeight);
            const effMaxW = Math.max(f.maxWidth, f.expandedWidth);
            const effMaxH = Math.max(f.maxHeight, f.expandedHeight);
            const maxAllowedW = Math.min(effMaxW, Math.max(effMinW, f.boundsWidth - f.x - f.edgeMargin));
            const maxAllowedH = Math.min(effMaxH, Math.max(effMinH, f.boundsHeight - f.y - f.edgeMargin));
            const nextW = Math.round(Math.max(effMinW, Math.min(maxAllowedW, startW + dx)));
            const nextH = Math.round(Math.max(effMinH, Math.min(maxAllowedH, startH + dy)));
            if (nextW !== startW || nextH !== startH) resized = true;
            f.width = nextW;
            f.height = nextH;
        }
        onReleased: {
            const f = resizeHandle.frame;
            if (!f.resizing) return;
            f.resizing = false;
            if (!resized) return;
            const isNowExpanded = (f.width >= f.expandedWidth - 28 || f.height >= f.expandedHeight - 36);
            f.expanded = isNowExpanded;
            f.geometryCommitted(f.x, f.y, f.width, f.height, f.expanded);
        }
        onCanceled: {
            const f = resizeHandle.frame;
            if (!f.resizing) return;
            const wasResized = resized;
            f.resizing = false;
            resized = false;
            if (!wasResized) return;
            const isNowExpanded = (f.width >= f.expandedWidth - 28 || f.height >= f.expandedHeight - 36);
            f.expanded = isNowExpanded;
            f.geometryCommitted(f.x, f.y, f.width, f.height, f.expanded);
        }
    }
}
