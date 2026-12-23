import QtQuick
import QtQuick.Layouts
import ".."

// Shared drill-in navigation row for popup hub views (Launcher, Appearance, Bar & Shell).
Rectangle {
    id: nav

    property string glyph: "settings"
    property string title: ""
    property string subtitle: ""
    property string badge: ""
    property string shortcut: ""
    property bool shortcutActive: false
    signal clicked()

    Shortcut {
        sequence: nav.shortcut
        enabled: nav.shortcut.length > 0 && nav.shortcutActive && nav.visible && nav.enabled
        onActivated: nav.clicked()
    }

    Layout.fillWidth: true
    implicitHeight: Theme.sf(46)
    radius: navM.pressed ? Theme.pressMorphRadius : Theme.shapeMedium
    color: navM.containsMouse ? Theme.alpha(Theme.foreground, 0.06) : "transparent"
    scale: navM.pressed ? 0.985 : 1.0
    Accessible.role: Accessible.Button
    Accessible.name: nav.subtitle.length > 0 ? (nav.title + ", " + nav.subtitle) : nav.title

    Behavior on radius { NumberAnimation { duration: Theme.motionFastSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionFastOvershoot } }

    Behavior on scale {
        NumberAnimation {
            duration: Theme.motionFastSpatialDuration
            easing.type: Theme.motionSpatialEasing
            easing.overshoot: Theme.motionFastOvershoot
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 6
        anchors.rightMargin: 6
        spacing: 10

        Rectangle {
            Layout.preferredWidth: Theme.sf(32)
            Layout.preferredHeight: Theme.sf(32)
            radius: Theme.radiusPill
            color: Theme.expressive ? Theme.primaryContainer : Theme.surface
            border.width: Theme.expressive ? 0 : 1
            border.color: Theme.outline_variant

            M3Icon {
                anchors.centerIn: parent
                icon: nav.glyph
                size: Theme.sf(15)
                color: Theme.primary
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1

            Text {
                Layout.fillWidth: true
                text: nav.title
                elide: Text.ElideRight
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
                color: Theme.foreground
            }
            Text {
                visible: nav.subtitle.length > 0
                Layout.fillWidth: true
                text: nav.subtitle
                elide: Text.ElideRight
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                color: Theme.on_surface_variant
            }
        }

        Rectangle {
            visible: nav.badge.length > 0
            implicitWidth: badgeTxt.implicitWidth + 12
            implicitHeight: Theme.sf(18)
            radius: Theme.radiusPill
            color: Theme.surfaceContainerHighest
            border.width: 1
            border.color: Theme.outline_variant

            Text {
                id: badgeTxt
                anchors.centerIn: parent
                text: nav.badge
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(9)
                font.bold: true
                color: Theme.on_surface_variant
            }
        }

        Rectangle {
            visible: nav.shortcut.length > 0
            implicitWidth: Math.max(Theme.sf(18), keyTxt.implicitWidth + 8)
            implicitHeight: Theme.sf(18)
            radius: Theme.radiusPill
            color: navM.containsMouse ? Theme.primaryContainer : Theme.surface
            border.width: 1
            border.color: navM.containsMouse ? Theme.primary : Theme.outline_variant

            Text {
                id: keyTxt
                anchors.centerIn: parent
                text: nav.shortcut.toUpperCase()
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(9)
                font.bold: true
                color: navM.containsMouse ? Theme.primary : Theme.on_surface_variant
            }
        }

        M3Icon {
            icon: "chevron_right"
            size: Theme.sf(15)
            color: navM.containsMouse ? Theme.foreground : Theme.outline
        }
    }

    MouseArea {
        id: navM
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: nav.clicked()
    }
}
