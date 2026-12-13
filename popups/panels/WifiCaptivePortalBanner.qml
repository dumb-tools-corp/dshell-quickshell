import QtQuick
import QtQuick.Layouts
import "../.."

// Captive portal sign-in banner (extracted from WifiPanel.qml).
Rectangle {
    id: banner

    property int fontSizeMicro: Math.max(9, Theme.fontSizeSmall - 1)

    Layout.fillWidth: true
    visible: WifiState.captivePortal && WifiState.hasInternet
    implicitHeight: portalRow.implicitHeight + 16
    radius: Config.cornerRadius
    color: Theme.alpha(Theme.warning, 0.14)
    border.color: Theme.alpha(Theme.warning, 0.55)
    border.width: 1

    RowLayout {
        id: portalRow
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: 10
        anchors.rightMargin: 8
        spacing: 8

        Text {
            text: Theme.icon("󰖟")
            font.family: Theme.iconFontFor("󰖟")
            font.pixelSize: Theme.fontSizeLarge
            color: Theme.warning
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1

            Text {
                Layout.fillWidth: true
                text: "Sign in to network"
                elide: Text.ElideRight
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
                color: Theme.foreground
            }

            Text {
                Layout.fillWidth: true
                text: "Network requires browser authentication"
                elide: Text.ElideRight
                font.family: Theme.fontFamily
                font.pixelSize: banner.fontSizeMicro
                color: Theme.on_surface_variant
            }
        }

        Rectangle {
            implicitWidth: 62
            implicitHeight: 24
            radius: Config.cornerRadius
            color: portalBtnM.containsMouse ? Theme.alpha(Theme.warning, 0.85) : Theme.warning
            Accessible.role: Accessible.Button
            Accessible.name: "Sign in to captive portal"

            Text {
                anchors.centerIn: parent
                text: "Sign in"
                font.family: Theme.fontFamily
                font.pixelSize: banner.fontSizeMicro
                font.bold: true
                color: Theme.on_warning
            }

            MouseArea {
                id: portalBtnM
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: WifiState.openCaptivePortal()
            }
        }
    }
}
