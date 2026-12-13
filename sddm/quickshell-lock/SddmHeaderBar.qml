import QtQuick

// Stage 1 Curtain for SDDM quickshell-lock theme:
// Crisp wallpaper overlay with upper-center bold clock/date, bottom cue,
// and click / swipe-up / key-press lift-to-sign-in interaction.
Item {
    id: curtainLayer

    property bool signInOpen: false
    property string fontFamily: "JetBrainsMono Nerd Font"
    property real fontScale: 1.0
    property date now: new Date()

    signal openSignInRequested(string initialChar)
    signal refreshLedsRequested()

    function focusCurtain() {
        curtainKeys.forceActiveFocus();
    }

    y: signInOpen ? -height * 0.22 : 0
    opacity: signInOpen ? 0.0 : 1.0
    visible: opacity > 0.01

    Behavior on y { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
    Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

    Item {
        id: curtainKeys
        focus: !curtainLayer.signInOpen
        Keys.onPressed: (ev) => {
            if (ev.key === Qt.Key_CapsLock || ev.key === Qt.Key_NumLock || ev.key === Qt.Key_Shift
                || ev.key === Qt.Key_Control || ev.key === Qt.Key_Alt || ev.key === Qt.Key_Meta) {
                curtainLayer.refreshLedsRequested();
                return;
            }
            const ch = ev.text || "";
            const isPrintable = ch.length === 1 && ch.charCodeAt(0) >= 0x20
                                && ev.key !== Qt.Key_Return && ev.key !== Qt.Key_Enter
                                && ev.key !== Qt.Key_Escape && ev.key !== Qt.Key_Tab
                                && ev.key !== Qt.Key_Backspace;
            curtainLayer.openSignInRequested(isPrintable ? ch : "");
            ev.accepted = true;
        }
    }

    MouseArea {
        anchors.fill: parent
        property real pressY: 0
        onPressed: (m) => { pressY = m.y; }
        onReleased: (m) => {
            if ((pressY - m.y) > 24 || Math.abs(pressY - m.y) < 12) {
                curtainLayer.openSignInRequested("");
            }
        }
    }

    // Iconic Upper-Center Clock & Date (exact match to LockScreen.qml)
    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(parent.height * 0.14)
        spacing: 6

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatTime(curtainLayer.now, "HH:mm")
            font.family: curtainLayer.fontFamily
            font.pixelSize: Math.round(108 * curtainLayer.fontScale)
            font.bold: true
            font.letterSpacing: -3
            color: "#ffffff"
            style: Text.Raised
            styleColor: Qt.rgba(0, 0, 0, 0.45)
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDate(curtainLayer.now, "dddd, d MMMM")
            font.family: curtainLayer.fontFamily
            font.pixelSize: Math.round(21 * curtainLayer.fontScale)
            font.weight: Font.Medium
            color: Qt.rgba(1, 1, 1, 0.92)
            style: Text.Raised
            styleColor: Qt.rgba(0, 0, 0, 0.45)
        }
    }

    // Bottom-center subtle cue
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 32
        text: "Click or press any key to unlock"
        font.family: curtainLayer.fontFamily
        font.pixelSize: Math.max(10, Math.round(12 * curtainLayer.fontScale))
        color: Qt.rgba(1, 1, 1, 0.72)
        style: Text.Raised
        styleColor: Qt.rgba(0, 0, 0, 0.45)
    }
}
