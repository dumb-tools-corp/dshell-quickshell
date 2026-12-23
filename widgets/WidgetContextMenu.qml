import QtQuick
import QtQuick.Layouts
import ".."

// Dedicated right-click context menu for desktop widgets (Expand/Collapse,
// Permissions, Stack switcher & Unstack, widget-specific actions, and Remove).
Rectangle {
    id: menu

    property bool open: false
    property real anchorX: 0
    property real anchorY: 0
    property var targetFrame: null
    property var hoveredRow: null

    property real animProgress: 0.0

    readonly property real originX: Math.max(0, Math.min(width, anchorX - x))
    readonly property real originY: Math.max(0, Math.min(height, anchorY - y))

    onOpenChanged: {
        if (open) {
            closeAnim.stop();
            animProgress = 0.0;
            openAnim.restart();
        } else {
            hoveredRow = null;
            openAnim.stop();
            closeAnim.restart();
        }
    }

    NumberAnimation {
        id: openAnim
        target: menu
        property: "animProgress"
        from: 0.0
        to: 1.0
        duration: 120
        easing.type: Easing.OutCubic
    }

    NumberAnimation {
        id: closeAnim
        target: menu
        property: "animProgress"
        to: 0.0
        duration: 85
        easing.type: Easing.OutCubic
    }

    readonly property string widgetId: targetFrame ? String(targetFrame.widgetId || "") : ""
    readonly property string widgetTitle: targetFrame ? String(targetFrame.title || "WIDGET") : "WIDGET"
    readonly property string widgetIcon: targetFrame ? String(targetFrame.icon || "widgets") : "widgets"
    readonly property bool isExpanded: !!(targetFrame && targetFrame.expanded)
    readonly property int stackCount: targetFrame ? (Number(targetFrame.stackCount) || 0) : 0
    readonly property int stackIndex: targetFrame ? (Number(targetFrame.stackIndex) || 0) : 0
    readonly property var stackMemberNames: (targetFrame && Array.isArray(targetFrame.stackMemberNames)) ? targetFrame.stackMemberNames : []
    readonly property string customActionLabel: (targetFrame && targetFrame.customActionLabel !== undefined) ? String(targetFrame.customActionLabel || "") : ""
    readonly property string customAction2Label: (targetFrame && targetFrame.customAction2Label !== undefined) ? String(targetFrame.customAction2Label || "") : ""

    signal dismissed()
    signal toggleExpandRequested()
    signal permissionsRequested(string widgetId)
    signal customActionRequested()
    signal customAction2Requested()
    signal stackShuffleRequested(int delta)
    signal stackSelectRequested(int index)
    signal stackUnstackRequested()
    signal closeWidgetRequested()

    readonly property real menuIconWidth: Math.max(20, Math.ceil(Theme.sf(15) * 1.25))
    readonly property var rowLabels: {
        const out = [{ text: menu.isExpanded ? "Collapse widget" : "Expand widget", bold: false }];
        if (menu.customActionLabel.length > 0) out.push({ text: menu.customActionLabel, bold: false });
        if (menu.customAction2Label.length > 0) out.push({ text: menu.customAction2Label, bold: false });
        if (menu.widgetId.length > 0) out.push({ text: "Permissions…", bold: false });
        if (menu.stackCount > 1) {
            out.push({ text: "Next widget in stack", bold: false });
            for (let i = 0; i < menu.stackMemberNames.length; i++) {
                out.push({ text: String(menu.stackMemberNames[i] || ""), bold: i === menu.stackIndex });
            }
            out.push({ text: "Unstack this widget", bold: false });
        }
        out.push({ text: "Remove widget", bold: true });
        return out;
    }
    readonly property real fittedWidth: Math.ceil(Math.max(
        rowMetrics.widest + menu.menuIconWidth + 46,
        titleMetrics.widest + menu.menuIconWidth + 40
    ))
    readonly property real maxMenuWidth: parent ? Math.max(140, parent.width - 24) : 360

    onVisibleChanged: if (!visible) hoveredRow = null

    visible: menu.open || menu.animProgress > 0.001
    enabled: menu.open
    opacity: menu.animProgress
    transform: Scale {
        origin.x: menu.originX
        origin.y: menu.originY
        xScale: 0.97 + 0.03 * menu.animProgress
        yScale: 0.97 + 0.03 * menu.animProgress
    }

    z: 100210
    width: Math.min(menu.maxMenuWidth, Math.max(140, menu.fittedWidth))
    height: menuCol.implicitHeight + 16
    radius: Theme.popupRadius
    color: Theme.surface
    border.width: Theme.popupBorderWidth
    border.color: Theme.popupBorderColor
    Accessible.role: Accessible.PopupMenu
    Accessible.name: menu.widgetTitle + " widget menu"

    ContextMenuMetrics {
        id: rowMetrics
        labels: menu.visible ? menu.rowLabels : []
        pixelSize: Theme.fontSizeSmall
    }

    ContextMenuMetrics {
        id: titleMetrics
        labels: menu.visible ? [menu.widgetTitle] : []
        pixelSize: Theme.sf(10)
        bold: true
        letterSpacing: 0.8
    }

    Column {
        id: menuCol
        anchors.fill: parent
        anchors.margins: 8
        spacing: 2

        // Compact widget title header
        RowLayout {
            width: menuCol.width
            height: 26
            spacing: 8

            M3Icon {
                Layout.leftMargin: 8
                Layout.preferredWidth: menu.menuIconWidth
                icon: menu.widgetIcon
                size: Theme.sf(14)
                color: Theme.primary
            }

            Text {
                Layout.fillWidth: true
                Layout.rightMargin: 8
                text: menu.widgetTitle
                elide: Text.ElideRight
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                font.bold: true
                font.letterSpacing: 0.8
                color: Theme.on_surface_variant
            }
        }

        Rectangle {
            width: parent.width
            height: 1
            color: Theme.alpha(Theme.outline_variant, 0.7)
        }

        WMenuRow {
            icon: menu.isExpanded ? "fullscreen_exit" : "fullscreen"
            label: menu.isExpanded ? "Collapse widget" : "Expand widget"
            onClicked: { menu.toggleExpandRequested(); menu.dismissed(); }
        }

        WMenuRow {
            visible: menu.customActionLabel.length > 0
            icon: "refresh"
            label: menu.customActionLabel
            onClicked: { menu.customActionRequested(); menu.dismissed(); }
        }

        WMenuRow {
            visible: menu.customAction2Label.length > 0
            icon: "tune"
            label: menu.customAction2Label
            onClicked: { menu.customAction2Requested(); menu.dismissed(); }
        }

        WMenuRow {
            visible: menu.widgetId.length > 0
            icon: "lock"
            label: "Permissions…"
            onClicked: { menu.permissionsRequested(menu.widgetId); menu.dismissed(); }
        }

        // Stack section (only shown when this widget is part of a stack)
        Rectangle {
            visible: menu.stackCount > 1
            width: parent.width
            height: 1
            color: Theme.alpha(Theme.outline_variant, 0.7)
        }

        Text {
            visible: menu.stackCount > 1
            leftPadding: 10
            topPadding: 4
            bottomPadding: 2
            text: "STACK (" + (menu.stackIndex + 1) + "/" + menu.stackCount + ")"
            font.family: Theme.fontFamily
            font.pixelSize: Theme.sf(9)
            font.bold: true
            font.letterSpacing: 0.7
            color: Theme.on_surface_variant
        }

        WMenuRow {
            visible: menu.stackCount > 1
            icon: "layers"
            label: "Next widget in stack"
            onClicked: { menu.stackShuffleRequested(1); menu.dismissed(); }
        }

        Repeater {
            model: menu.stackCount > 1 ? menu.stackMemberNames : []
            delegate: WMenuRow {
                required property string modelData
                required property int index
                readonly property bool isCurrent: index === menu.stackIndex
                icon: isCurrent ? "radio_button_checked" : "circle"
                label: modelData
                accent: isCurrent
                onClicked: {
                    if (!isCurrent) menu.stackSelectRequested(index);
                    menu.dismissed();
                }
            }
        }

        WMenuRow {
            visible: menu.stackCount > 1
            icon: "layers_clear"
            label: "Unstack this widget"
            onClicked: { menu.stackUnstackRequested(); menu.dismissed(); }
        }

        Rectangle {
            width: parent.width
            height: 1
            color: Theme.alpha(Theme.outline_variant, 0.7)
        }

        WMenuRow {
            icon: "close"
            label: "Remove widget"
            toneColor: Theme.error
            onClicked: { menu.closeWidgetRequested(); menu.dismissed(); }
        }
    }

    component WMenuRow: Rectangle {
        id: mRow
        property string icon: ""
        property string label: ""
        property bool accent: false
        property color toneColor: "transparent"
        signal clicked()

        readonly property bool isHovered: menu.hoveredRow === mRow

        width: menuCol.width
        height: 34
        radius: Theme.controlRadius
        color: mRow.isHovered
            ? (mRow.accent ? Theme.primaryContainer : Theme.surfaceContainerHigh)
            : "transparent"
        Behavior on color { ColorAnimation { duration: 75; easing.type: Easing.OutCubic } }
        Accessible.role: Accessible.MenuItem
        Accessible.name: mRow.label

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            spacing: 10

            M3Icon {
                Layout.preferredWidth: menu.menuIconWidth
                icon: mRow.icon
                size: Theme.sf(15)
                color: mRow.toneColor.a > 0 ? mRow.toneColor
                     : (mRow.accent ? Theme.primary : Theme.foreground)
            }

            Text {
                Layout.fillWidth: true
                text: mRow.label
                elide: Text.ElideRight
                color: mRow.toneColor.a > 0 ? mRow.toneColor
                     : (mRow.accent ? Theme.primary : Theme.foreground)
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: mRow.accent || mRow.toneColor.a > 0
            }
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: menu.hoveredRow = mRow
            onExited: if (menu.hoveredRow === mRow) menu.hoveredRow = null
            onClicked: mRow.clicked()
        }
    }
}
