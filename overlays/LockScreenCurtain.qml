import QtQuick
import ".."

// Stage 1 of the LockScreen: full-bleed wallpaper curtain with the Windows 11
// upper-center clock/date, at-a-glance pills, and key/click/swipe unlock input.
Item {
    id: curtain

    required property var lockRoot
    property bool signInOpen: false
    property date now: new Date()
    property string nextEventText: ""
    property int unreadNotifications: 0

    function takeFocus() {
        curtainKeys.forceActiveFocus();
    }

    anchors.fill: parent
    y: signInOpen ? -height * 0.22 : 0
    opacity: signInOpen ? 0.0 : 1.0
    visible: opacity > 0.01

    Behavior on y { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
    Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

    // Captures ANY key press on the curtain to seamlessly slide up into Sign-In
    Item {
        id: curtainKeys
        focus: !signInOpen
        Keys.onPressed: (ev) => {
            if (ev.key === Qt.Key_CapsLock || ev.key === Qt.Key_NumLock) {
                capsDelayCurtain.restart();
                return;
            }
            if (ev.key === Qt.Key_Shift || ev.key === Qt.Key_Control || ev.key === Qt.Key_Alt || ev.key === Qt.Key_Meta
                || ev.key === Qt.Key_WakeUp || ev.key === Qt.Key_Sleep || ev.key === Qt.Key_Suspend
                || ev.key === Qt.Key_Hibernate || ev.key === Qt.Key_PowerOff || ev.key === Qt.Key_PowerDown
                || ev.key === Qt.Key_unknown || ev.key === 0) {
                return;
            }
            if (lockRoot.tryGraceUnlock()) {
                ev.accepted = true;
                return;
            }
            lockRoot.openSignIn("");
            ev.accepted = true;
        }
    }

    Timer {
        id: capsDelayCurtain
        interval: 60
        repeat: false
        onTriggered: lockRoot.refreshLockLeds()
    }

    // Click, swipe upward, or move mouse (during grace window) anywhere on curtain
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        property real pressY: 0
        property real moveAnchorX: -1
        property real moveAnchorY: -1
        onPositionChanged: (m) => {
            if (!lockRoot.inGracePeriod()) return;
            if (moveAnchorX < 0) {
                moveAnchorX = m.x;
                moveAnchorY = m.y;
                return;
            }
            const dx = m.x - moveAnchorX;
            const dy = m.y - moveAnchorY;
            if ((dx * dx + dy * dy) >= 256) {
                lockRoot.tryGraceUnlock();
            }
        }
        onPressed: (m) => {
            pressY = m.y;
            if (lockRoot.tryGraceUnlock()) return;
        }
        onReleased: (m) => {
            if ((pressY - m.y) > 24 || Math.abs(pressY - m.y) < 12) {
                lockRoot.openSignIn("");
            }
        }
    }

    // Iconic Windows 11 Upper-Center Clock & Date
    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(parent.height * 0.14)
        spacing: 6

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatTime(now, "HH:mm")
            font.family: Theme.fontFamily
            font.pixelSize: Math.round(108 * Config.fontScale)
            font.bold: true
            font.letterSpacing: -3
            color: "#ffffff"
            style: Text.Raised
            styleColor: Qt.rgba(0, 0, 0, 0.45)
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDate(now, "dddd, d MMMM")
            font.family: Theme.fontFamily
            font.pixelSize: Math.round(21 * Config.fontScale)
            font.weight: Font.Medium
            color: Qt.rgba(1, 1, 1, 0.92)
            style: Text.Raised
            styleColor: Qt.rgba(0, 0, 0, 0.45)
        }

        // At-a-glance curtain info (Next Calendar Event + Privacy-safe Unread Pill)
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: !Config.lockScreenPrivacy && (nextEventText.length > 0 || unreadNotifications > 0)
            spacing: 10
            topPadding: 10

            Rectangle {
                visible: !Config.lockScreenPrivacy && nextEventText.length > 0
                height: 30
                width: Math.min(440, evRow.implicitWidth + 24)
                radius: Theme.controlRadius
                color: Qt.rgba(0, 0, 0, 0.46)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.20)

                Row {
                    id: evRow
                    anchors.centerIn: parent
                    spacing: 7
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Theme.icon("calendar_month")
                        font.family: Theme.iconFontFor("calendar_month")
                        font.pixelSize: Theme.iconPx("calendar_month", Theme.fontSize)
                        color: Theme.primary
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(390, implicitWidth)
                        text: nextEventText
                        elide: Text.ElideRight
                        font.family: Theme.fontFamily; font.pixelSize: Theme.sf(12); font.weight: Font.Medium
                        color: Qt.rgba(1, 1, 1, 0.94)
                    }
                }
            }

            Rectangle {
                visible: !Config.lockScreenPrivacy && unreadNotifications > 0
                height: 30
                width: unreadRow.implicitWidth + 20
                radius: Theme.controlRadius
                color: Qt.rgba(0, 0, 0, 0.46)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.20)

                Row {
                    id: unreadRow
                    anchors.centerIn: parent
                    spacing: 6
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Theme.icon("notifications")
                        font.family: Theme.iconFontFor("notifications")
                        font.pixelSize: Theme.iconPx("notifications", Theme.fontSize)
                        color: Theme.secondary
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: unreadNotifications + " unread"
                        font.family: Theme.fontFamily; font.pixelSize: Theme.sf(12); font.weight: Font.Medium
                        color: Qt.rgba(1, 1, 1, 0.94)
                    }
                }
            }
        }
    }

    // Bottom-center subtle unlock cue
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 28
        height: 32
        width: cueRow.implicitWidth + 22
        radius: Theme.controlRadius
        color: Qt.rgba(0, 0, 0, 0.32)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.16)

        Row {
            id: cueRow
            anchors.centerIn: parent
            spacing: 7
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Theme.icon("keyboard")
                font.family: Theme.iconFontFor("keyboard")
                font.pixelSize: Theme.iconPx("keyboard", Theme.fontSize)
                color: Qt.rgba(1, 1, 1, 0.86)
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Click or press any key to unlock"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(12)
                color: Qt.rgba(1, 1, 1, 0.82)
            }
        }
    }
}
