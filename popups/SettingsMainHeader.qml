import QtQuick
import QtQuick.Layouts
import ".."

// Top header bar of SettingsPopup main view: User session status pill and Power menu button.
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

    spacing: 6

    Rectangle {
        id: userPill
        readonly property bool focusRing: activeFocus && hdrRoot.keyboardNavActive
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: hdrRoot.userName + " session status"
        Layout.fillWidth: true
        Layout.minimumWidth: 110
        height: 30
        radius: Theme.controlRadius
        color: (userPillMouse.containsMouse || focusRing) ? Theme.surfaceContainerHigh : "transparent"
        border.width: focusRing ? 2 : 1
        border.color: focusRing ? Theme.primary : Theme.outline_variant

        Keys.onReturnPressed: hdrRoot.openViewRequested("status")
        Keys.onSpacePressed: hdrRoot.openViewRequested("status")
        KeyNavigation.right: settingsAppBtn
        KeyNavigation.down: hdrRoot.downLeftTarget

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 6
            anchors.rightMargin: 8
            spacing: 7

            Rectangle {
                id: avatarWrap
                Layout.preferredWidth: 22
                Layout.preferredHeight: 22
                radius: 0
                color: Theme.surface_variant
                border.width: 1
                border.color: ShellHealth.hasAlert ? Theme.warning : Theme.outline_variant
                clip: true

                Image {
                    id: hdrAvatar
                    anchors.fill: parent
                    source: hdrRoot.avatarPath
                    sourceSize: Qt.size(44, 44)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    visible: status === Image.Ready
                }

                Text {
                    anchors.centerIn: parent
                    visible: hdrAvatar.status !== Image.Ready
                    text: Theme.icon("󰀄")
                    font.family: Theme.iconFontFor("󰀄")
                    font.pixelSize: Theme.sf(12)
                    color: Theme.primary
                }
            }

            Text {
                Layout.fillWidth: true
                text: hdrRoot.userName
                elide: Text.ElideRight
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
                color: Theme.foreground
            }

            Rectangle {
                visible: ShellHealth.hasAlert
                width: 6
                height: 6
                radius: 0
                color: ShellHealth.alertSeverity === "error" ? Theme.error : Theme.warning
            }

            Text {
                text: Theme.icon("󰅂")
                font.family: Theme.iconFontFor("󰅂")
                font.pixelSize: Math.max(10, Math.round(12 * Config.fontScale))
                color: Theme.on_surface_variant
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

    // Direct Full Settings App button (Windows 11 / macOS Control Center parity)
    Rectangle {
        id: settingsAppBtn
        readonly property bool focusRing: activeFocus && hdrRoot.keyboardNavActive

        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: "Open Settings app"
        Layout.preferredWidth: 30
        Layout.preferredHeight: 30
        radius: Theme.controlRadius
        color: (settingsBtnMouse.containsMouse || focusRing) ? Theme.surfaceContainerHigh : "transparent"
        border.width: focusRing ? 2 : 1
        border.color: focusRing ? Theme.primary : (settingsBtnMouse.containsMouse ? Theme.alpha(Theme.foreground, 0.28) : Theme.outline_variant)

        Keys.onReturnPressed: hdrRoot.openViewRequested("general")
        Keys.onSpacePressed: hdrRoot.openViewRequested("general")
        KeyNavigation.left: userPill
        KeyNavigation.right: powerMenuBtn
        KeyNavigation.down: hdrRoot.downRightTarget

        M3Icon {
            anchors.centerIn: parent
            icon: "settings"
            size: Theme.sf(15)
            color: settingsBtnMouse.containsMouse ? Theme.primary : Theme.foreground
        }

        MouseArea {
            id: settingsBtnMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                hdrRoot.clearKeyboardNavRequested();
                hdrRoot.openViewRequested("general");
            }
        }
    }

    // Single Power button -> slides into PowerPanel subview
    Rectangle {
        id: powerMenuBtn
        readonly property bool focusRing: activeFocus && hdrRoot.keyboardNavActive

        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: "Power options"
        Layout.preferredWidth: 30
        Layout.preferredHeight: 30
        radius: Theme.controlRadius
        color: (powerBtnMouse.containsMouse || focusRing) ? Theme.alpha(Theme.error, 0.22) : "transparent"
        border.width: focusRing ? 2 : 1
        border.color: focusRing ? Theme.primary : (powerBtnMouse.containsMouse ? Theme.error : Theme.outline_variant)

        Keys.onReturnPressed: hdrRoot.openViewRequested("power")
        Keys.onSpacePressed: hdrRoot.openViewRequested("power")
        KeyNavigation.left: settingsAppBtn
        KeyNavigation.down: hdrRoot.downRightTarget

        Text {
            anchors.centerIn: parent
            text: Theme.icon("󰐥")
            font.family: Theme.iconFontFor("󰐥")
            font.pixelSize: Math.max(11, Math.round(14 * Config.fontScale))
            color: powerBtnMouse.containsMouse ? Theme.error : Theme.foreground
        }

        MouseArea {
            id: powerBtnMouse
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
