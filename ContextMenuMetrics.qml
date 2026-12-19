import QtQuick

// Hidden text-width probe for context menus. Labels can be plain strings or
// objects with { text, bold } so menus can size themselves to their widest row.
Item {
    id: root

    visible: false
    width: 0
    height: 0

    property var labels: []
    property string fontFamily: Theme.fontFamily
    property int pixelSize: Theme.fontSizeSmall
    property bool bold: false
    property real letterSpacing: 0
    property real widest: 0

    function recalc() {
        let maxWidth = 0;
        for (let i = 0; i < measureRepeater.count; i++) {
            const item = measureRepeater.itemAt(i);
            if (item) maxWidth = Math.max(maxWidth, item.implicitWidth);
        }
        widest = Math.ceil(maxWidth);
    }

    onLabelsChanged: Qt.callLater(root.recalc)
    onPixelSizeChanged: Qt.callLater(root.recalc)
    onBoldChanged: Qt.callLater(root.recalc)
    onLetterSpacingChanged: Qt.callLater(root.recalc)
    Component.onCompleted: Qt.callLater(root.recalc)

    Repeater {
        id: measureRepeater
        model: root.labels
        onCountChanged: Qt.callLater(root.recalc)
        delegate: Text {
            required property var modelData

            visible: false
            text: {
                if (typeof modelData === "string") return modelData;
                if (modelData && modelData.text !== undefined) return String(modelData.text);
                if (modelData && modelData.label !== undefined) return String(modelData.label);
                return "";
            }
            font.family: root.fontFamily
            font.pixelSize: root.pixelSize
            font.bold: (modelData && typeof modelData === "object" && modelData.bold !== undefined)
                ? !!modelData.bold : root.bold
            font.letterSpacing: root.letterSpacing
            onImplicitWidthChanged: Qt.callLater(root.recalc)
            Component.onCompleted: Qt.callLater(root.recalc)
        }
    }
}
