import QtQuick
import QtQuick.Layouts
import ".."

// Stepped 0% / 35% / 70% / 100% opacity selector shared by Bar and Dock settings pages.
RowLayout {
    id: row

    property string label: "Opacity"
    property real displayedOpacity: 1.0
    property bool locked: false
    signal selectedOpacity(real val)

    Layout.fillWidth: true
    spacing: 4
    opacity: enabled ? 1.0 : 0.45

    Text {
        Layout.fillWidth: true
        text: row.label
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.foreground
    }

    Repeater {
        model: [
            { val: 0.0,  min: -1.0,  max: 0.175, label: "0%" },
            { val: 0.35, min: 0.175, max: 0.525, label: "35%" },
            { val: 0.7,  min: 0.525, max: 0.85,  label: "70%" },
            { val: 1.0,  min: 0.85,  max: 2.0,   label: "100%" }
        ]
        delegate: Rectangle {
            id: opPill
            required property var modelData
            readonly property bool sel: row.displayedOpacity >= modelData.min && row.displayedOpacity < modelData.max
            readonly property bool interactive: row.enabled && !row.locked

            implicitWidth: Math.max(36, opLbl.implicitWidth + 10)
            implicitHeight: 24
            radius: Theme.radiusPill
            opacity: row.locked ? (sel ? 1.0 : 0.45) : 1.0
            color: sel ? Theme.primary : (opM.containsMouse && interactive ? Theme.surfaceContainerHighest : Theme.surface)
            border.width: 1
            border.color: sel ? Theme.primary : Theme.outline_variant
            Accessible.role: Accessible.Button
            Accessible.name: row.label + " " + opPill.modelData.label

            Behavior on color { ColorAnimation { duration: 120 } }
            Behavior on opacity { NumberAnimation { duration: 120 } }

            Text {
                id: opLbl
                anchors.centerIn: parent
                text: opPill.modelData.label
                font.family: Theme.fontFamily
                font.pixelSize: Theme.sf(10)
                font.bold: opPill.sel
                color: opPill.sel ? Theme.on_primary : Theme.foreground
            }

            MouseArea {
                id: opM
                anchors.fill: parent
                enabled: opPill.interactive
                hoverEnabled: opPill.interactive
                cursorShape: opPill.interactive ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: row.selectedOpacity(opPill.modelData.val)
            }
        }
    }
}
