import QtQuick
import QtQuick.Effects
import ".."

// Wallpaper layer for LockScreen: crisp base image, frosted MultiEffect blur,
// and a legibility vignette that responds to the sign-in state.
Item {
    id: wp

    property bool signInOpen: false
    property bool softwareRendering: false
    property string wallpaperUrl: ""

    Rectangle {
        anchors.fill: parent
        color: Theme.background
    }

    Image {
        id: wpImage
        anchors.fill: parent
        source: wp.wallpaperUrl
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        sourceSize: Qt.size(Math.max(1, Math.round(wp.width)), Math.max(1, Math.round(wp.height)))
        smooth: true
        visible: wp.softwareRendering && wpImage.status === Image.Ready
    }

    MultiEffect {
        anchors.fill: parent
        scale: wp.signInOpen ? 1.06 : 1.0
        source: wpImage
        visible: !wp.softwareRendering && wpImage.status === Image.Ready
        blurEnabled: blur > 0.001
        blurMax: 52
        blur: wp.signInOpen ? 0.72 : 0.0
        brightness: wp.signInOpen ? -0.18 : -0.04

        Behavior on blur { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
        Behavior on brightness { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
    }

    // Subtle vignette for crisp legibility on both light & dark wallpapers
    Rectangle {
        anchors.fill: parent
        opacity: wp.signInOpen ? 1.0 : 0.65
        Behavior on opacity { NumberAnimation { duration: 260 } }
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, wp.signInOpen ? 0.42 : 0.34) }
            GradientStop { position: 0.5; color: Qt.rgba(0, 0, 0, wp.signInOpen ? 0.34 : 0.08) }
            GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, wp.signInOpen ? 0.58 : 0.45) }
        }
    }
}
