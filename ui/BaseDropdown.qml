import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."

// Base UI Dropdown / Select field with an elevated floating listbox.
// Renders in Overlay.overlay so parent cards/flickables with clip:true never clip the menu.
// Options accept { id, label }, { v, l }, or { value, label }.
Item {
    id: root

    property var options: []
    property var currentValue: null
    property string placeholder: "Select…"
    property int controlHeight: 30
    property bool fillWidth: false
    property string accessibleName: ""
    property string icon: ""

    signal selected(var value)

    property int _highlightIndex: -1
    readonly property int _rowHeight: 30

    readonly property int _currentIndex: {
        const cur = String(root.currentValue === undefined || root.currentValue === null ? "" : root.currentValue);
        for (let i = 0; i < root.options.length; i++) {
            if (String(root._valOf(root.options[i])) === cur) return i;
        }
        return -1;
    }
    readonly property string currentLabel: root._currentIndex >= 0
        ? root._labelOf(root.options[root._currentIndex]) : root.placeholder
    readonly property bool _hovered: fieldMouse.containsMouse && root.enabled
    readonly property bool _pressed: fieldMouse.pressed && root.enabled
    readonly property bool _focused: popup.visible || root.activeFocus

    function _valOf(item) {
        if (item === undefined || item === null) return "";
        if (typeof item !== "object") return item;
        if (item.value !== undefined) return item.value;
        if (item.v !== undefined) return item.v;
        return item.id !== undefined ? item.id : "";
    }
    function _labelOf(item) {
        if (item === undefined || item === null) return "";
        if (typeof item !== "object") return String(item);
        if (item.label !== undefined) return String(item.label);
        if (item.l !== undefined) return String(item.l);
        return String(root._valOf(item));
    }

    implicitWidth: root.fillWidth ? 160 : (fieldRow.implicitWidth + 28)
    implicitHeight: root.controlHeight
    Layout.fillWidth: root.fillWidth
    activeFocusOnTab: true
    opacity: root.enabled ? 1.0 : 0.42

    function openMenu() {
        if (!root.enabled || !Array.isArray(root.options) || root.options.length === 0) return;
        root._highlightIndex = root._currentIndex >= 0 ? root._currentIndex : 0;
        root._placeMenu();
        popup.open();
        Qt.callLater(() => {
            menuList.positionViewAtIndex(Math.max(0, root._highlightIndex), ListView.Contain);
            menuList.forceActiveFocus();
        });
    }
    function closeMenu() { if (popup.visible) popup.close(); }
    function _placeMenu() {
        const overlay = Overlay.overlay;
        const win = root.Window.window;
        const hostW = (overlay && overlay.width > 0) ? overlay.width : ((win && win.width > 0) ? win.width : 1280);
        const hostH = (overlay && overlay.height > 0) ? overlay.height : ((win && win.height > 0) ? win.height : 800);
        const p = overlay ? root.mapToItem(overlay, 0, 0) : root.mapToItem(null, 0, 0);

        const n = Array.isArray(root.options) ? root.options.length : 0;
        const pad = Theme.spaceSNudge * 2;
        const spacing = Theme.spaceXXS;
        const contentH = Math.max(root._rowHeight + pad, n * root._rowHeight + Math.max(0, n - 1) * spacing + pad);
        const spaceBelow = Math.max(0, hostH - (p.y + root.height) - 10);
        const spaceAbove = Math.max(0, p.y - 10);
        const capH = Math.min(320, Math.max(100, hostH - 28));
        const openBelow = (spaceBelow >= Math.min(contentH, capH)) || (spaceBelow >= spaceAbove);
        const availH = Math.max(root._rowHeight + pad, openBelow ? spaceBelow : spaceAbove);
        const finalH = Math.min(contentH, capH, availH);

        const menuW = Math.max(root.width, 196);
        popup.width = Math.min(menuW, Math.max(120, hostW - 20));
        popup.height = finalH;

        const targetX = Math.max(10, Math.min(p.x, hostW - popup.width - 10));
        const targetY = openBelow ? (p.y + root.height + 4) : Math.max(10, p.y - finalH - 4);
        popup.x = overlay ? targetX : (targetX - p.x);
        popup.y = overlay ? targetY : (targetY - p.y);
    }
    function _moveHighlight(delta) {
        const n = root.options.length;
        if (n === 0) return;
        const cur = root._highlightIndex < 0 ? Math.max(0, root._currentIndex) : root._highlightIndex;
        root._highlightIndex = ((cur + delta) % n + n) % n;
        menuList.positionViewAtIndex(root._highlightIndex, ListView.Contain);
    }
    function _activateIndex(idx) {
        if (idx < 0 || idx >= root.options.length) return;
        const val = root._valOf(root.options[idx]);
        popup.close();
        root.forceActiveFocus();
        root.selected(val);
    }

    Keys.onDownPressed: (ev) => { root.openMenu(); ev.accepted = true; }
    Keys.onUpPressed: (ev) => { root.openMenu(); ev.accepted = true; }
    Keys.onReturnPressed: (ev) => { root.openMenu(); ev.accepted = true; }
    Keys.onEnterPressed: (ev) => { root.openMenu(); ev.accepted = true; }
    Keys.onSpacePressed: (ev) => { root.openMenu(); ev.accepted = true; }
    Keys.onPressed: (ev) => {
        if (ev.key === Qt.Key_F4 || (ev.key === Qt.Key_Down && ev.modifiers & Qt.AltModifier)) {
            root.openMenu();
            ev.accepted = true;
        }
    }

    Rectangle {
        id: field
        anchors.fill: parent
        radius: Theme.radiusMedium
        color: root._pressed ? Theme.bg1Pressed : (root._hovered ? Theme.bg1Hover : Theme.bg1)
        border.width: Theme.strokeThin
        border.color: root._hovered ? Theme.stroke1Hover : Theme.stroke1
        clip: true

        Behavior on color { ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingEasyEase } }
        Behavior on border.color { ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingEasyEase } }

        Rectangle {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: Theme.strokeThin
            color: root._hovered ? Theme.strokeAccessibleHover : Theme.strokeAccessible
        }

        Rectangle {
            id: focusBar
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: Theme.strokeThick
            color: Theme.compoundBrandStroke
            transform: Scale {
                origin.x: focusBar.width * 0.5
                xScale: root._focused ? 1.0 : 0.0
                Behavior on xScale {
                    NumberAnimation {
                        duration: root._focused ? Theme.durationNormal : Theme.durationUltraFast
                        easing.type: root._focused ? Theme.easingDecelerate : Theme.easingAccelerate
                    }
                }
            }
        }

        RowLayout {
            id: fieldRow
            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: Theme.spaceMNudge; rightMargin: Theme.spaceS }
            spacing: Theme.spaceS

            BaseIcon { visible: root.icon.length > 0; icon: root.icon; size: Theme.sf(13); color: Theme.fg3 }

            Text {
                Layout.fillWidth: true
                text: root.currentLabel
                elide: Text.ElideRight
                color: root._currentIndex >= 0 ? Theme.fg1 : Theme.fg3
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeCaption1
                font.weight: Font.Medium
            }

            BaseIcon {
                icon: "chevron-down"
                size: Theme.sf(14)
                color: root._focused ? Theme.compoundBrandFg : Theme.fg3
                rotation: popup.visible ? 180 : 0
                Behavior on rotation { NumberAnimation { duration: Theme.durationFast; easing.type: Theme.easingDecelerate } }
            }
        }

        MouseArea {
            id: fieldMouse
            anchors.fill: parent
            enabled: root.enabled
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            Accessible.role: Accessible.ComboBox
            Accessible.name: root.accessibleName.length > 0 ? root.accessibleName : "Select option"
            onClicked: {
                root.forceActiveFocus();
                if (popup.visible) popup.close();
                else root.openMenu();
            }
        }
    }

    Popup {
        id: popup
        parent: Overlay.overlay
        width: Math.max(root.width, 196)
        padding: Theme.spaceSNudge
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        onClosed: root.forceActiveFocus()

        enter: Transition {
            NumberAnimation {
                property: "opacity"
                from: 0.0
                to: 1.0
                duration: Theme.durationUltraFast
                easing.type: Theme.easingDecelerate
            }
        }

        background: Rectangle {
            radius: Theme.radiusMedium
            color: Theme.bg1
            border.width: Theme.popupBorderWidth
            border.color: Theme.popupBorderColor
        }

        contentItem: ListView {
            id: menuList
            clip: true
            spacing: Theme.spaceXXS
            focus: true
            boundsBehavior: Flickable.StopAtBounds
            model: root.options
            ScrollBar.vertical: BaseScrollBar {}

            Keys.onDownPressed: (ev) => { root._moveHighlight(1); ev.accepted = true; }
            Keys.onUpPressed: (ev) => { root._moveHighlight(-1); ev.accepted = true; }
            Keys.onReturnPressed: (ev) => { root._activateIndex(root._highlightIndex); ev.accepted = true; }
            Keys.onEnterPressed: (ev) => { root._activateIndex(root._highlightIndex); ev.accepted = true; }
            Keys.onSpacePressed: (ev) => { root._activateIndex(root._highlightIndex); ev.accepted = true; }
            Keys.onEscapePressed: (ev) => { popup.close(); ev.accepted = true; }

            delegate: Item {
                id: optDelegate
                required property var modelData
                required property int index
                readonly property bool isCurrent: String(root._valOf(modelData)) === String(root.currentValue)

                width: menuList.width
                height: root._rowHeight

                BaseMenuItem {
                    id: optItem
                    anchors.fill: parent
                    label: root._labelOf(optDelegate.modelData)
                    selected: popup.visible ? (optDelegate.index === root._highlightIndex) : optDelegate.isCurrent
                    trailingIcon: optDelegate.isCurrent ? "check" : ""
                    onClicked: root._activateIndex(optDelegate.index)
                }

                Rectangle {
                    visible: optDelegate.isCurrent
                    anchors { left: parent.left; leftMargin: 2; verticalCenter: parent.verticalCenter }
                    width: 3
                    height: 14
                    radius: Theme.radiusCircular
                    color: Theme.compoundBrandBg
                }
            }
        }
    }
}
