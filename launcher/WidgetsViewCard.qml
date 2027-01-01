import QtQuick
import QtQuick.Layouts
import ".."

// Single Base UI desktop widget card delegate in WidgetsView's 2-column grid.
Rectangle {
    id: wCard

    required property var modelData
    required property int index
    required property var cfg
    property bool isSel: false
    property string confirmCardUninstallId: ""

    readonly property bool isOn: Config.desktopWidgetsEnabled && !!(cfg && cfg.enabled)
    readonly property bool isExp: !!(cfg && cfg.expanded)
    readonly property bool configurable: !!modelData.hasSettings

    signal hovered(int rowIndex)
    signal toggled(int rowIndex, string widgetId)
    signal contextRequested(int rowIndex, var meta)
    signal uninstallClicked(string widgetId)
    signal configureClicked(string widgetId)
    signal expandToggled(string widgetId, bool nextExpanded)

    Layout.fillWidth: true
    Layout.fillHeight: true
    Layout.preferredWidth: 1
    implicitHeight: wCol.implicitHeight + 20
    radius: Theme.launcherCardRadius
    color: {
        if (wCardMouse.pressed) return Theme.cardBgPressed;
        if (isSel) return Theme.cardBgSelected;
        if (isOn) return wCardMouse.containsMouse ? Theme.cardBgHover : Theme.cardBg;
        return wCardMouse.containsMouse ? Theme.bg2Hover : Theme.bg2;
    }
    border.width: isSel ? Theme.strokeThick : Theme.strokeThin
    border.color: isSel ? Theme.compoundBrandStroke : (isOn ? Theme.alpha(Theme.compoundBrandStroke, 0.45) : Theme.stroke2)
    Accessible.role: Accessible.CheckBox
    Accessible.name: wCard.modelData.name + (wCard.isOn ? " (Enabled)" : " (Disabled)")

    Behavior on color { ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingEasyEase } }
    Behavior on border.color { ColorAnimation { duration: Theme.durationFaster; easing.type: Theme.easingEasyEase } }

    // Clicking the card body toggles the widget; right-click opens options menu
    MouseArea {
        id: wCardMouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onEntered: wCard.hovered(wCard.index)
        onClicked: (ev) => {
            if (ev.button === Qt.RightButton) wCard.contextRequested(wCard.index, wCard.modelData);
            else wCard.toggled(wCard.index, wCard.modelData.id);
        }
    }

    ColumnLayout {
        id: wCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Theme.spaceMNudge
        spacing: 7

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.spaceMNudge

            Rectangle {
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                radius: Theme.launcherControlRadius
                color: wCard.isOn ? Theme.brandBg2 : Theme.bg1
                border.width: Theme.strokeThin
                border.color: wCard.isOn ? Theme.alpha(Theme.compoundBrandStroke, 0.30) : Theme.stroke2

                BaseIcon {
                    anchors.centerIn: parent
                    icon: wCard.modelData.icon || "layout-grid"
                    color: wCard.isOn ? Theme.compoundBrandFg : Theme.fg3
                    size: Theme.sf(16)
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    Layout.fillWidth: true
                    text: wCard.modelData.name
                    color: Theme.fg1
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeCaption1
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                Text {
                    Layout.fillWidth: true
                    text: {
                        const parts = [wCard.modelData.category];
                        if (wCard.modelData.source !== "builtin") parts.push("External");
                        if (wCard.isOn) parts.push(wCard.isExp ? "Expanded" : "Compact");
                        return parts.join(" · ");
                    }
                    color: wCard.isOn ? Theme.compoundBrandFg : (wCard.modelData.source !== "builtin" ? Theme.warning : Theme.fg3)
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeCaption2
                    elide: Text.ElideRight
                }
            }

            Row {
                Layout.alignment: Qt.AlignVCenter
                spacing: Theme.spaceXS

                // Direct 2-click Uninstall button for external widgets
                BaseButton {
                    visible: wCard.modelData.source !== "builtin" && wCard.confirmCardUninstallId === wCard.modelData.id
                    anchors.verticalCenter: parent.verticalCenter
                    variant: "danger"
                    size: "xs"
                    label: "Uninstall"
                    accessibleName: "Confirm uninstall " + wCard.modelData.name
                    onClicked: wCard.uninstallClicked(String(wCard.modelData.id))
                }

                BaseIconButton {
                    visible: wCard.modelData.source !== "builtin" && wCard.confirmCardUninstallId !== wCard.modelData.id
                    anchors.verticalCenter: parent.verticalCenter
                    icon: "trash-2"
                    variant: "standard"
                    danger: true
                    buttonSize: 24
                    iconSize: Theme.sf(12)
                    accessibleName: "Uninstall " + wCard.modelData.name
                    onClicked: wCard.uninstallClicked(String(wCard.modelData.id))
                }

                // Settings button (only for configurable widgets)
                BaseIconButton {
                    visible: wCard.configurable
                    anchors.verticalCenter: parent.verticalCenter
                    icon: "pencil"
                    variant: "standard"
                    buttonSize: 24
                    iconSize: Theme.sf(12)
                    accessibleName: "Configure " + wCard.modelData.name
                    onClicked: wCard.configureClicked(wCard.modelData.id)
                }

                // Compact/expand toggle button (only when enabled)
                BaseIconButton {
                    visible: wCard.isOn
                    anchors.verticalCenter: parent.verticalCenter
                    icon: wCard.isExp ? "minimize-2" : "maximize-2"
                    variant: "standard"
                    buttonSize: 24
                    iconSize: Theme.sf(12)
                    accessibleName: wCard.isExp ? ("Switch " + wCard.modelData.name + " to compact") : ("Switch " + wCard.modelData.name + " to expanded")
                    onClicked: wCard.expandToggled(wCard.modelData.id, !wCard.isExp)
                }
            }

            BaseSwitch {
                size: "small"
                checked: wCard.isOn
                onToggled: wCard.toggled(wCard.index, wCard.modelData.id)
            }
        }

        Text {
            id: descText
            Layout.fillWidth: true
            Layout.minimumHeight: Math.ceil(font.pixelSize * 1.38 * 2)
            text: wCard.modelData.desc
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
            color: Theme.fg3
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeCaption2
        }
    }
}
