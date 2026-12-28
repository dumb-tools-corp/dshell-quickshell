import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."

// Material 3 Expressive Select / Dropdown field with a Popup menu.
// Options accept { id, label }, { v, l }, or { value, label }. The menu flips
// above the field when there is not enough room below it in the window.
Item {
    id: root

    // Array of { value (or id/v), label (or l) }
    property var options: []
    property var currentValue: null
    property string placeholder: "Select…"
    property int controlHeight: 30
    property bool fillWidth: false
    property string accessibleName: ""
    property string icon: ""

    signal selected(var value)

    property int _highlightIndex: -1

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

    function _valOf(item) {
        if (item === undefined || item === null) return "";
        if (typeof item !== "object") return item;
        if (item.value !== undefined) return item.value;
        if (item.v !== undefined) return item.v;
        if (item.id !== undefined) return item.id;
        return "";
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
    opacity: root.enabled ? 1 : 0.42

    function openMenu() {
        if (!root.enabled || root.options.length === 0) return;
        root._highlightIndex = root._currentIndex >= 0 ? root._currentIndex : 0;
        root._placeMenu();
        popup.open();
        Qt.callLater(() => {
            menuList.positionViewAtIndex(Math.max(0, root._highlightIndex), ListView.Contain);
            menuList.forceActiveFocus();
        });
    }
    function closeMenu() {
        if (popup.visible) popup.close();
    }
    function _placeMenu() {
        const win = root.Window.window;
        const winW = (win && win.width > 0) ? win.width : 1280;
        const winH = (win && win.height > 0) ? win.height : 800;
        const p = root.mapToItem(null, 0, 0);
        const contentH = Math.max(36, root.options.length * 36 + Math.max(0, root.options.length - 1) * 2 + 12);
        const spaceBelow = Math.max(0, winH - (p.y + root.height) - 12);
        const spaceAbove = Math.max(0, p.y - 12);
        const capH = Math.min(320, Math.max(120, winH - 32));
        const openBelow = (spaceBelow >= Math.min(contentH, capH)) || (spaceBelow >= spaceAbove);
        const availH = openBelow ? spaceBelow : spaceAbove;
        const finalH = Math.max(72, Math.min(contentH, capH, Math.max(72, availH)));
        popup.height = finalH;
        popup.y = openBelow ? (root.height + 4) : -(finalH + 4);
        const menuW = Math.max(root.width, 184);
        const overflowRight = (p.x + menuW) - (winW - 10);
        popup.x = overflowRight > 0 ? Math.max(-p.x + 10, -overflowRight) : 0;
    }
    function _moveHighlight(delta) {
        if (root.options.length === 0) return;
        const n = root.options.length;
        const cur = root._highlightIndex < 0 ? (root._currentIndex >= 0 ? root._currentIndex : 0) : root._highlightIndex;
        root._highlightIndex = ((cur + delta) % n + n) % n;
        menuList.positionViewAtIndex(root._highlightIndex, ListView.Contain);
    }
    function _activateHighlighted() {
        if (root._highlightIndex < 0 || root._highlightIndex >= root.options.length) return;
        const val = root._valOf(root.options[root._highlightIndex]);
        popup.close();
        root.forceActiveFocus();
        root.selected(val);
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
        radius: Theme.controlRadius
        color: root._hovered ? Theme.surfaceContainerHigh : Theme.surfaceContainerLow
        border.width: (popup.visible || root.activeFocus) ? 2 : 1
        border.color: (popup.visible || root.activeFocus)
            ? Theme.primary
            : Theme.outline_variant
        clip: true

        Behavior on color { ColorAnimation { duration: Theme.motionFastEffectsDuration } }

        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: Theme.stateLayer(Theme.foreground, root._hovered, root._pressed, false)
        }

        RowLayout {
            id: fieldRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 10
            anchors.rightMargin: 8
            spacing: 8

            M3Icon {
                visible: root.icon.length > 0
                icon: root.icon
                size: Theme.sf(13)
                color: Theme.on_surface_variant
            }

            Text {
                Layout.fillWidth: true
                text: root.currentLabel
                elide: Text.ElideRight
                color: root._currentIndex >= 0 ? Theme.foreground : Theme.on_surface_variant
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                font.weight: Font.Medium
            }

            M3Icon {
                icon: popup.visible ? "expand_less" : "expand_more"
                size: Theme.sf(14)
                color: (popup.visible || root.activeFocus) ? Theme.primary : Theme.on_surface_variant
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

        width: Math.max(root.width, 184)
        height: Math.min(320, Math.max(44, root.options.length * 36 + Math.max(0, root.options.length - 1) * 2 + 12))
        padding: 6
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent
        onClosed: root.forceActiveFocus()

        background: Rectangle {
            radius: Theme.popupRadius
            color: Theme.surfaceContainer
            border.width: Theme.popupBorderWidth
            border.color: Theme.popupBorderColor
        }

        contentItem: ListView {
            id: menuList
            clip: true
            spacing: 2
            focus: true
            boundsBehavior: Flickable.StopAtBounds
            model: root.options
            ScrollBar.vertical: M3ScrollBar {}

            Keys.onDownPressed: (ev) => { root._moveHighlight(1); ev.accepted = true; }
            Keys.onUpPressed: (ev) => { root._moveHighlight(-1); ev.accepted = true; }
            Keys.onReturnPressed: (ev) => { root._activateHighlighted(); ev.accepted = true; }
            Keys.onEnterPressed: (ev) => { root._activateHighlighted(); ev.accepted = true; }
            Keys.onSpacePressed: (ev) => { root._activateHighlighted(); ev.accepted = true; }
            Keys.onEscapePressed: (ev) => { popup.close(); ev.accepted = true; }

            delegate: M3MenuItem {
                required property var modelData
                required property int index

                width: menuList.width
                label: root._labelOf(modelData)
                selected: {
                    if (popup.visible) return index === root._highlightIndex;
                    return String(root._valOf(modelData)) === String(root.currentValue);
                }
                trailingIcon: String(root._valOf(modelData)) === String(root.currentValue) ? "check" : ""
                onClicked: root._activateIndex(index)
            }
        }
    }
}
