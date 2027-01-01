import QtQuick
import QtQuick.Layouts
import ".."

// Top header bar of SettingsPopup main view: User session & system status profile + Settings & Power actions.
RowLayout {
    id: hdrRoot

    required property string userName
    required property string avatarPath
    required property bool keyboardNavActive
    property Item downLeftTarget: null
    property Item downRightTarget: null

    readonly property alias userPillItem: userPill

    signal openViewRequested(string name)
    signal clearKeyboardNavRequested()

    spacing: Theme.spaceSNudge

    // Left: Two-line user profile + live system health status (clicks into SystemStatusPanel)
    Rectangle {
        id: userPill
        readonly property bool focusRing: activeFocus && hdrRoot.keyboardNavActive
        readonly property bool hovered: userPillMouse.containsMouse
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: hdrRoot.userName + " session status"
        Layout.fillWidth: true
        Layout.minimumWidth: 140
        implicitHeight: 42
        Layout.alignment: Qt.AlignVCenter
        radius: Theme.controlRadius
        color: userPillMouse.pressed
            ? Theme.subtleBgPressed
            : ((hovered || focusRing) ? Theme.subtleBgHover : "transparent")
        border.width: focusRing ? Theme.strokeThick : 0
        border.color: focusRing ? Theme.strokeFocus : "transparent"

        Behavior on color { ColorAnimation { duration: Theme.durationUltraFast } }

        Keys.onReturnPressed: hdrRoot.openViewRequested("status")
        Keys.onSpacePressed: hdrRoot.openViewRequested("status")
        KeyNavigation.right: settingsAppBtn
        KeyNavigation.down: hdrRoot.downLeftTarget

        RowLayout {
            id: userRow
            anchors.fill: parent
            anchors.leftMargin: 4
            anchors.rightMargin: 8
            spacing: 10

            Rectangle {
                id: avatarWrap
                Layout.preferredWidth: 34
                Layout.preferredHeight: 34
                Layout.alignment: Qt.AlignVCenter
                radius: Theme.controlRadius
                color: Theme.bg2
                border.width: 1
                border.color: ShellHealth.hasAlert
                    ? (ShellHealth.alertSeverity === "error" ? Theme.error : Theme.warning)
                    : Theme.alpha(Theme.fg1, 0.14)
                clip: true

                Image {
                    id: hdrAvatar
                    anchors.fill: parent
                    source: hdrRoot.avatarPath
                    sourceSize: Qt.size(68, 68)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    visible: status === Image.Ready
                }

                BaseIcon {
                    anchors.centerIn: parent
                    visible: hdrAvatar.status !== Image.Ready
                    icon: "circle-user"
                    size: Theme.sf(16)
                    color: Theme.compoundBrandFg
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 1

                Text {
                    Layout.fillWidth: true
                    text: hdrRoot.userName
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                    font.weight: Font.DemiBold
                    color: Theme.fg1
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 5

                    Rectangle {
                        Layout.preferredWidth: 6
                        Layout.preferredHeight: 6
                        Layout.alignment: Qt.AlignVCenter
                        radius: Theme.radiusCircular
                        color: ShellHealth.hasAlert
                            ? (ShellHealth.alertSeverity === "error" ? Theme.error : Theme.warning)
                            : (ShellHealth.totalUpdates > 0 ? Theme.compoundBrandFg : Theme.success)
                    }

                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: {
                            if (ShellHealth.hasAlert) {
                                return ShellHealth.alertCount === 1
                                    ? "1 system alert"
                                    : (ShellHealth.alertCount + " system alerts");
                            }
                            if (ShellHealth.totalUpdates > 0) {
                                return ShellHealth.totalUpdates === 1
                                    ? "1 update available"
                                    : (ShellHealth.totalUpdates + " updates available");
                            }
                            return "System healthy";
                        }
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.sf(10.5)
                        color: ShellHealth.hasAlert
                            ? (ShellHealth.alertSeverity === "error" ? Theme.error : Theme.warning)
                            : (userPill.hovered ? Theme.fg2 : Theme.fg3)
                        Behavior on color { ColorAnimation { duration: Theme.durationUltraFast } }
                    }
                }
            }
        }

        MouseArea {
            id: userPillMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                hdrRoot.clearKeyboardNavRequested();
                hdrRoot.openViewRequested("status");
            }
        }
    }

    // Right: Paired 42x42 subtle-surface action tiles matching userPill height
    Rectangle {
        id: settingsAppBtn
        readonly property bool focusRing: activeFocus && hdrRoot.keyboardNavActive
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: "Open Settings app"
        Layout.preferredWidth: userPill.implicitHeight
        Layout.preferredHeight: userPill.implicitHeight
        Layout.alignment: Qt.AlignVCenter
        radius: Theme.controlRadius
        color: settingsMouse.pressed
            ? Theme.bg2Pressed
            : ((settingsMouse.containsMouse || focusRing) ? Theme.bg1Hover : Theme.cardBg)
        border.width: focusRing ? Theme.strokeThick : 0
        border.color: focusRing ? Theme.strokeFocus : "transparent"

        Behavior on color { ColorAnimation { duration: Theme.durationUltraFast } }

        Keys.onReturnPressed: hdrRoot.openViewRequested("general")
        Keys.onSpacePressed: hdrRoot.openViewRequested("general")
        KeyNavigation.left: userPill
        KeyNavigation.right: powerMenuBtn
        KeyNavigation.down: hdrRoot.downRightTarget

        BaseIcon {
            anchors.centerIn: parent
            icon: "settings"
            size: Theme.sf(15)
            color: (settingsMouse.containsMouse || settingsAppBtn.focusRing) ? Theme.fg1 : Theme.fg2
            Behavior on color { ColorAnimation { duration: Theme.durationUltraFast } }
        }

        MouseArea {
            id: settingsMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                hdrRoot.clearKeyboardNavRequested();
                hdrRoot.openViewRequested("general");
            }
        }
    }

    Rectangle {
        id: powerMenuBtn
        readonly property bool focusRing: activeFocus && hdrRoot.keyboardNavActive
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: "Power options"
        Layout.preferredWidth: userPill.implicitHeight
        Layout.preferredHeight: userPill.implicitHeight
        Layout.alignment: Qt.AlignVCenter
        radius: Theme.controlRadius
        color: powerMouse.pressed
            ? Theme.alpha(Theme.error, 0.24)
            : ((powerMouse.containsMouse || focusRing) ? Theme.alpha(Theme.error, 0.16) : Theme.cardBg)
        border.width: focusRing ? Theme.strokeThick : 0
        border.color: focusRing ? Theme.strokeFocus : "transparent"

        Behavior on color { ColorAnimation { duration: Theme.durationUltraFast } }

        Keys.onReturnPressed: hdrRoot.openViewRequested("power")
        Keys.onSpacePressed: hdrRoot.openViewRequested("power")
        KeyNavigation.left: settingsAppBtn
        KeyNavigation.down: hdrRoot.downRightTarget

        BaseIcon {
            anchors.centerIn: parent
            icon: "power"
            size: Theme.sf(15)
            color: Theme.error
        }

        MouseArea {
            id: powerMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                hdrRoot.clearKeyboardNavRequested();
                hdrRoot.openViewRequested("power");
            }
        }
    }
}
