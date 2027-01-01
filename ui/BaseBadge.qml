import QtQuick
import ".."

// Base UI Badge.
// Appearances: "filled" | "tint" | "outline" | "subtle"
// Tones:       "brand" | "neutral" | "danger" | "warning" | "success"
Rectangle {
    id: root

    property string text: ""
    property string icon: ""
    property string appearance: "tint"
    property string tone: "brand"
    property bool circular: false
    property bool compact: false

    readonly property string _app: appearance.toLowerCase()
    readonly property string _tone: tone.toLowerCase()

    readonly property color _baseColor: {
        if (_tone === "danger") return Theme.error;
        if (_tone === "warning") return Theme.warning;
        if (_tone === "success") return Theme.success;
        if (_tone === "neutral") return Theme.bg6;
        return Theme.brandBg;
    }

    readonly property color _onFilledColor: {
        if (_tone === "danger") return Theme.on_error;
        if (_tone === "warning") return Theme.on_warning;
        if (_tone === "success") return Theme.on_success;
        if (_tone === "neutral") return Theme.fg1;
        return Theme.fgOnBrand;
    }

    readonly property color _tintBgColor: {
        if (_tone === "danger") return Theme.alpha(Theme.error, 0.16);
        if (_tone === "warning") return Theme.alpha(Theme.warning, 0.16);
        if (_tone === "success") return Theme.alpha(Theme.success, 0.16);
        if (_tone === "neutral") return Theme.bg2;
        return Theme.brandBg2;
    }

    readonly property color _tintFgColor: {
        if (_tone === "danger") return Theme.error;
        if (_tone === "warning") return Theme.warning;
        if (_tone === "success") return Theme.success;
        if (_tone === "neutral") return Theme.fg2;
        return Theme.compoundBrandFg;
    }

    readonly property color _fgColor: _app === "filled" ? _onFilledColor : _tintFgColor
    readonly property int _padX: circular ? 0 : (compact ? Theme.spaceSNudge : Theme.spaceS)

    implicitHeight: compact ? 18 : 22
    implicitWidth: circular ? implicitHeight : Math.max(implicitHeight, badgeRow.implicitWidth + _padX * 2)
    radius: Theme.windowRounding

    color: {
        if (_app === "filled") return _baseColor;
        if (_app === "outline" || _app === "subtle") return "transparent";
        return _tintBgColor;
    }

    border.width: (_app === "outline" || _app === "tint") ? Theme.strokeThin : 0
    border.color: {
        if (_app === "outline") return _tone === "neutral" ? Theme.stroke1 : _baseColor;
        if (_app === "tint") return _tone === "neutral" ? Theme.stroke2 : Theme.alpha(_baseColor, 0.30);
        return "transparent";
    }

    Row {
        id: badgeRow
        anchors.centerIn: parent
        spacing: (root.icon.length > 0 && root.text.length > 0) ? Theme.spaceXS : 0

        BaseIcon {
            visible: root.icon.length > 0
            anchors.verticalCenter: parent.verticalCenter
            icon: root.icon
            size: root.compact ? Theme.sf(10) : Theme.sf(12)
            color: root._fgColor
        }

        Text {
            visible: root.text.length > 0
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            color: root._fgColor
            font.family: Theme.fontFamily
            font.pixelSize: root.compact ? Theme.fontSizeCaption2 : Theme.fontSizeCaption1
            font.weight: Font.DemiBold
        }
    }
}
