import QtQuick
import QtQuick.Layouts
import "../popups"
import ".."

// Single desktop widget card delegate in WidgetsView's 2-column grid.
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
    Layout.preferredWidth: 1
    implicitHeight: wCol.implicitHeight + 20
    radius: Config.cornerRadius
    color: isSel
           ? Theme.alpha(Theme.primary, 0.14)
           : (isOn
              ? Theme.alpha(Theme.surface_variant, wCardMouse.containsMouse ? 0.85 : 0.68)
              : Theme.alpha(Theme.surface_variant, wCardMouse.containsMouse ? 0.50 : 0.28))
    border.width: isSel ? 2 : 1
    border.color: isSel ? Theme.primary : (isOn ? Theme.alpha(Theme.primary, 0.40) : Theme.outline_variant)
    Accessible.role: Accessible.CheckBox
    Accessible.name: wCard.modelData.name + (wCard.isOn ? " (Enabled)" : " (Disabled)")

    Behavior on border.color { ColorAnimation { duration: 100 } }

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
        anchors.margins: 10
        spacing: 7

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Rectangle {
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                radius: Config.cornerRadius
                color: wCard.isOn
                       ? Theme.alpha(Theme.primary, 0.16)
                       : Theme.alpha(Theme.foreground, 0.05)

                Text {
                    anchors.centerIn: parent
                    text: Theme.icon(wCard.modelData.icon)
                    color: wCard.isOn ? Theme.primary : Theme.on_surface_variant
                    font.family: Theme.iconFontFor(wCard.modelData.icon)
                    font.pixelSize: Theme.iconPx(wCard.modelData.icon, Math.max(13, Math.round(16 * Config.fontScale)))
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    Layout.fillWidth: true
                    text: wCard.modelData.name
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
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
                    color: wCard.isOn ? Theme.primary : (wCard.modelData.source !== "builtin" ? Theme.warning : Theme.outline)
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.max(8, Math.round(9 * Config.fontScale))
                    elide: Text.ElideRight
                }
            }

            // Direct 2-click Uninstall button for external widgets
            Rectangle {
                id: uninstCardBtn
                visible: wCard.modelData.source !== "builtin"
                readonly property bool armed: wCard.confirmCardUninstallId === wCard.modelData.id
                width: armed ? 60 : 24
                height: 24
                radius: Config.cornerRadius
                color: armed ? Theme.error
                     : (uninstCardM.containsMouse ? Theme.alpha(Theme.error, 0.18) : "transparent")
                border.width: (armed || uninstCardM.containsMouse) ? 1 : 0
                border.color: Theme.error
                Accessible.role: Accessible.Button
                Accessible.name: armed ? ("Confirm uninstall " + wCard.modelData.name) : ("Uninstall " + wCard.modelData.name)

                Text {
                    anchors.centerIn: parent
                    text: uninstCardBtn.armed ? "Uninstall" : Theme.icon("󰆴")
                    color: uninstCardBtn.armed ? Theme.on_error : (uninstCardM.containsMouse ? Theme.error : Theme.outline)
                    font.family: uninstCardBtn.armed ? Theme.fontFamily : Theme.iconFontFor("󰆴")
                    font.pixelSize: uninstCardBtn.armed ? 9 : Theme.iconPx("󰆴", Math.max(10, Math.round(12 * Config.fontScale)))
                    font.bold: uninstCardBtn.armed
                }

                MouseArea {
                    id: uninstCardM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: wCard.uninstallClicked(String(wCard.modelData.id))
                }
            }

            // Ghost settings button (only for configurable widgets)
            Rectangle {
                visible: wCard.configurable
                width: 24
                height: 24
                radius: Config.cornerRadius
                color: penM.containsMouse ? Theme.alpha(Theme.primary, 0.20) : "transparent"
                Accessible.role: Accessible.Button
                Accessible.name: "Configure " + wCard.modelData.name

                Text {
                    anchors.centerIn: parent
                    text: Theme.icon("󰏫")
                    color: penM.containsMouse ? Theme.primary : Theme.on_surface_variant
                    font.family: Theme.iconFontFor("󰏫")
                    font.pixelSize: Math.max(10, Math.round(12 * Config.fontScale))
                }

                MouseArea {
                    id: penM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: wCard.configureClicked(wCard.modelData.id)
                }
            }

            // Ghost compact/expand button (only when enabled)
            Rectangle {
                visible: wCard.isOn
                width: 24
                height: 24
                radius: Config.cornerRadius
                color: expM.containsMouse ? Theme.alpha(Theme.foreground, 0.10) : "transparent"

                Text {
                    anchors.centerIn: parent
                    text: Theme.icon(wCard.isExp ? "󰊔" : "󰊓")
                    color: expM.containsMouse ? Theme.foreground : Theme.on_surface_variant
                    font.family: Theme.iconFontFor(wCard.isExp ? "󰊔" : "󰊓")
                    font.pixelSize: Theme.sf(12)
                }

                MouseArea {
                    id: expM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: wCard.expandToggled(wCard.modelData.id, !wCard.isExp)
                }
            }

            ToggleSwitch {
                checked: wCard.isOn
                onToggled: wCard.toggled(wCard.index, wCard.modelData.id)
            }
        }

        Text {
            Layout.fillWidth: true
            text: wCard.modelData.desc
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
            color: Theme.alpha(Theme.on_surface_variant, 0.88)
            font.family: Theme.fontFamily
            font.pixelSize: Math.max(9, Math.round(10 * Config.fontScale))
        }
    }
}
