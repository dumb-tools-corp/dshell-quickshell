import QtQuick
import QtQuick.Layouts

// Bottom utility bars for SDDM quickshell-lock theme:
// - Bottom-left session picker with upward popover menu
// - Bottom-right keyboard layout pill & keyboard-navigable power menu popover
Item {
    id: bottomBar

    property bool signInOpen: false
    property bool allowPowerActions: true
    property var sessionsList: []
    property int currentSessionIdx: 0
    property string activeSessionName: "Hyprland"
    property bool sessionMenuOpen: false

    property var powerActions: []
    property bool powerMenuOpen: false
    property string confirmPowerAction: ""
    property int powerFocusIndex: 0

    property bool hasMultipleKbLayouts: false
    property string currentKbShortName: "US"

    property string fontFamily: "JetBrainsMono Nerd Font"
    property int fontSizeSmall: 11
    property int cornerRadius: 0

    property color cSurface: "#0a0a0a"
    property color cSurfaceVariant: "#141414"
    property color cForeground: "#ededed"
    property color cOnSurfaceVariant: "#a1a1aa"
    property color cPrimary: "#458e3b"
    property color cError: "#eb413a"
    property color cOnError: "#fafafa"
    property color cWarning: "#f2a420"
    property color cOnWarning: "#050505"
    property color popupBorderColor: Qt.rgba(1, 1, 1, 0.16)

    signal sessionSelected(int idx)
    signal sessionMenuToggled()
    signal powerFocusChanged(int idx)
    signal powerActionTriggered(string actionId)
    signal powerMenuClosed()
    signal powerMenuToggled()
    signal keyboardLayoutCycled()
    signal userActivity()

    function alpha(c, a) {
        const col = Qt.color(c);
        return Qt.rgba(col.r, col.g, col.b, a);
    }

    function focusPowerMenu() {
        powerMenuBox.forceActiveFocus();
    }

    // =============================================================
    // BOTTOM-LEFT SESSION PICKER (Visible on Sign-In)
    // =============================================================
    Item {
        visible: bottomBar.signInOpen && bottomBar.sessionsList.length > 0
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.leftMargin: 28
        anchors.bottomMargin: 24
        width: sessBtn.width
        height: sessBtn.height

        Rectangle {
            visible: bottomBar.sessionMenuOpen
            anchors.left: parent.left
            anchors.bottom: sessBtn.top
            anchors.bottomMargin: 8
            width: 220
            implicitHeight: smCol.implicitHeight + 12
            radius: bottomBar.cornerRadius
            color: bottomBar.alpha(bottomBar.cSurface, 0.94)
            border.width: 1
            border.color: bottomBar.popupBorderColor

            ColumnLayout {
                id: smCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 6
                spacing: 2

                Repeater {
                    model: bottomBar.sessionsList
                    delegate: Rectangle {
                        id: smItem
                        required property int index
                        required property var modelData
                        readonly property bool selected: bottomBar.currentSessionIdx === index
                        Layout.fillWidth: true
                        height: 32
                        radius: bottomBar.cornerRadius
                        color: selected ? bottomBar.alpha(bottomBar.cPrimary, 0.22)
                             : (smM.containsMouse ? bottomBar.cSurfaceVariant : "transparent")

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 8
                            Text {
                                text: smItem.selected ? "󰄬" : "󰖲"
                                font.family: bottomBar.fontFamily
                                font.pixelSize: 13
                                color: smItem.selected ? bottomBar.cPrimary : bottomBar.cOnSurfaceVariant
                            }
                            Text {
                                Layout.fillWidth: true
                                text: smItem.modelData ? smItem.modelData.name : ""
                                elide: Text.ElideRight
                                font.family: bottomBar.fontFamily
                                font.pixelSize: bottomBar.fontSizeSmall
                                font.bold: smItem.selected
                                color: bottomBar.cForeground
                            }
                        }

                        MouseArea {
                            id: smM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: bottomBar.sessionSelected(smItem.index)
                        }
                    }
                }
            }
        }

        Rectangle {
            id: sessBtn
            height: 36
            width: sessRow.implicitWidth + 20
            radius: bottomBar.cornerRadius
            color: bottomBar.sessionMenuOpen || sessBtnM.containsMouse
                   ? Qt.rgba(1, 1, 1, 0.18)
                   : Qt.rgba(0, 0, 0, 0.34)
            border.width: bottomBar.sessionMenuOpen ? 1 : 0
            border.color: Qt.rgba(1, 1, 1, 0.28)

            Row {
                id: sessRow
                anchors.centerIn: parent
                spacing: 8
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "󰖲"
                    font.family: bottomBar.fontFamily
                    font.pixelSize: 14
                    color: "#ffffff"
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: bottomBar.activeSessionName
                    font.family: bottomBar.fontFamily
                    font.pixelSize: bottomBar.fontSizeSmall
                    color: Qt.rgba(1, 1, 1, 0.90)
                }
            }

            MouseArea {
                id: sessBtnM
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: bottomBar.sessionMenuToggled()
            }
        }
    }

    // =============================================================
    // SHARED BOTTOM-RIGHT UTILITY STRIP (Mirrors LockScreen.qml)
    // =============================================================
    Item {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: 28
        anchors.bottomMargin: 24
        width: utilRow.implicitWidth
        height: utilRow.implicitHeight

        // Upward Power Menu Popover (keyboard-navigable, exact match to LockScreen.qml)
        Rectangle {
            id: powerMenuBox
            visible: bottomBar.signInOpen && bottomBar.powerMenuOpen && bottomBar.allowPowerActions
            anchors.right: parent.right
            anchors.bottom: utilRow.top
            anchors.bottomMargin: 8
            width: 184
            implicitHeight: pmCol.implicitHeight + 12
            radius: bottomBar.cornerRadius
            color: bottomBar.alpha(bottomBar.cSurface, 0.94)
            border.width: 1
            border.color: bottomBar.popupBorderColor

            Keys.onPressed: (ev) => {
                bottomBar.userActivity();
                const n = bottomBar.powerActions.length;
                if (ev.key === Qt.Key_Up) {
                    bottomBar.powerFocusChanged((bottomBar.powerFocusIndex - 1 + n) % n);
                    ev.accepted = true;
                } else if (ev.key === Qt.Key_Down) {
                    bottomBar.powerFocusChanged((bottomBar.powerFocusIndex + 1) % n);
                    ev.accepted = true;
                } else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter || ev.key === Qt.Key_Space) {
                    const act = bottomBar.powerActions[bottomBar.powerFocusIndex];
                    if (act) bottomBar.powerActionTriggered(act.id);
                    ev.accepted = true;
                } else if (ev.key === Qt.Key_Escape || ev.key === Qt.Key_Tab) {
                    bottomBar.powerMenuClosed();
                    ev.accepted = true;
                }
            }

            ColumnLayout {
                id: pmCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 6
                spacing: 2

                Repeater {
                    model: bottomBar.powerActions
                    delegate: Rectangle {
                        id: pmItem
                        required property int index
                        required property var modelData
                        readonly property bool armed: bottomBar.confirmPowerAction === modelData.id
                        readonly property bool kbFocused: powerMenuBox.activeFocus && bottomBar.powerFocusIndex === index
                        Layout.fillWidth: true
                        height: 34
                        radius: bottomBar.cornerRadius
                        color: armed
                               ? (modelData.danger ? bottomBar.cError : bottomBar.cWarning)
                               : ((pmM.containsMouse || kbFocused) ? bottomBar.cSurfaceVariant : "transparent")
                        border.width: kbFocused && !armed ? 1 : 0
                        border.color: bottomBar.cPrimary

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 10
                            Text {
                                text: pmItem.modelData.glyph
                                font.family: bottomBar.fontFamily
                                font.pixelSize: 14
                                color: pmItem.armed
                                       ? (pmItem.modelData.danger ? bottomBar.cOnError : bottomBar.cOnWarning)
                                       : (pmItem.modelData.danger && (pmM.containsMouse || pmItem.kbFocused) ? bottomBar.cError : bottomBar.cForeground)
                            }
                            Text {
                                Layout.fillWidth: true
                                text: pmItem.armed ? ("Confirm " + pmItem.modelData.label) : pmItem.modelData.label
                                font.family: bottomBar.fontFamily
                                font.pixelSize: bottomBar.fontSizeSmall
                                font.bold: pmItem.armed
                                color: pmItem.armed
                                       ? (pmItem.modelData.danger ? bottomBar.cOnError : bottomBar.cOnWarning)
                                       : bottomBar.cForeground
                            }
                        }

                        MouseArea {
                            id: pmM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: bottomBar.powerFocusChanged(pmItem.index)
                            onClicked: bottomBar.powerActionTriggered(pmItem.modelData.id)
                        }
                    }
                }
            }
        }

        Row {
            id: utilRow
            spacing: 10

            // Keyboard layout pill (if multiple layouts exist)
            Rectangle {
                visible: bottomBar.signInOpen && bottomBar.hasMultipleKbLayouts
                height: 36
                width: kbRow.implicitWidth + 18
                radius: bottomBar.cornerRadius
                color: kbM.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(0, 0, 0, 0.34)

                Row {
                    id: kbRow
                    anchors.centerIn: parent
                    spacing: 6
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "󰌌"
                        font.family: bottomBar.fontFamily
                        font.pixelSize: 14
                        color: "#ffffff"
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: bottomBar.currentKbShortName
                        font.family: bottomBar.fontFamily
                        font.pixelSize: bottomBar.fontSizeSmall
                        font.bold: true
                        color: "#ffffff"
                    }
                }

                MouseArea {
                    id: kbM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: bottomBar.keyboardLayoutCycled()
                }
            }

            // Power Menu Icon Button (shown on Sign-In screen, mirrors LockScreen.qml)
            Rectangle {
                visible: bottomBar.signInOpen && bottomBar.allowPowerActions
                width: 36
                height: 36
                radius: bottomBar.cornerRadius
                color: bottomBar.powerMenuOpen || pwrBtnM.containsMouse
                       ? Qt.rgba(1, 1, 1, 0.18)
                       : Qt.rgba(0, 0, 0, 0.34)
                border.width: bottomBar.powerMenuOpen ? 1 : 0
                border.color: Qt.rgba(1, 1, 1, 0.28)

                Text {
                    anchors.centerIn: parent
                    text: "󰐥"
                    font.family: bottomBar.fontFamily
                    font.pixelSize: 16
                    color: "#ffffff"
                }

                MouseArea {
                    id: pwrBtnM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: bottomBar.powerMenuToggled()
                }
            }
        }
    }
}
