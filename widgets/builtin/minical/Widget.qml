import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property var widgetApi: null
    property var widgetMeta: null

    readonly property var api: root.widgetApi
    readonly property bool liveActive: api ? !!api.liveActive : false
    readonly property bool expanded: api ? !!api.expanded : false
    readonly property var pal: api ? api.theme : ({
        foreground: "#eee", surface: "#1e1e2e", surface_variant: "#2a2a3c",
        on_surface_variant: "#aaa", primary: "#89b4fa", on_primary: "#111",
        secondary: "#cba6f7", on_secondary: "#111", warning: "#f9e2af",
        on_warning: "#111", error: "#f38ba8", on_error: "#111",
        success: "#a6e3a1", on_success: "#111", outline: "#6c7086",
        outline_variant: "#45475a", background: "#11111b",
        color0: "#111", color1: "#f38", color2: "#a6e", color3: "#f9e",
        color4: "#89b", color5: "#cba", color6: "#94e2d5", color7: "#cdd",
        color8: "#585", fontFamily: "monospace", fontSize: 12,
        fontSizeSmall: 10, fontSizeLarge: 14, fontScale: 1,
        cornerRadius: 6, isDark: true, wallpaperRevision: 0
    })

    function alpha(c, a) {
        return api ? api.alpha(c, a) : c;
    }

    property date today: new Date()
    property int viewYear: today.getFullYear()
    property int viewMonth: today.getMonth()
    readonly property var weekdays: ["M", "T", "W", "T", "F", "S", "S"]
    readonly property var monthNames: ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    readonly property bool isCurrentMonth: viewYear === today.getFullYear() && viewMonth === today.getMonth()

    readonly property string headerAction2Text: "‹"
    readonly property string headerActionText: "›"
    readonly property string headerBadgeText: root.monthNames[root.viewMonth] + " " + root.viewYear
    readonly property color headerBadgeColor: root.pal.foreground

    function onHeaderAction2() {
        shiftMonth(-1);
    }

    function onHeaderAction() {
        shiftMonth(1);
    }

    function jumpToday() {
        viewYear = today.getFullYear();
        viewMonth = today.getMonth();
    }

    function refreshToday() {
        const d = new Date();
        if (d.getDate() !== root.today.getDate() || d.getMonth() !== root.today.getMonth() || d.getFullYear() !== root.today.getFullYear()) {
            const wasCur = root.isCurrentMonth;
            root.today = d;
            if (wasCur) {
                root.viewYear = d.getFullYear();
                root.viewMonth = d.getMonth();
            }
        }
    }

    onLiveActiveChanged: {
        if (liveActive) refreshToday();
    }

    Timer {
        interval: 60000
        running: root.liveActive
        repeat: true
        onTriggered: root.refreshToday()
    }

    function shiftMonth(delta) {
        const d = new Date(viewYear, viewMonth + delta, 1);
        viewYear = d.getFullYear();
        viewMonth = d.getMonth();
    }

    function cells() {
        const first = new Date(viewYear, viewMonth, 1);
        const startOff = (first.getDay() + 6) % 7; // Mon=0
        const daysInCur = new Date(viewYear, viewMonth + 1, 0).getDate();
        const out = [];
        for (let i = 0; i < startOff; i++) out.push({ d: 0, isToday: false });
        for (let d = 1; d <= daysInCur; d++) {
            const isT = (viewYear === today.getFullYear() && viewMonth === today.getMonth() && d === today.getDate());
            out.push({ d: d, isToday: isT });
        }
        return out;
    }

    readonly property var dayCells: cells()

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 4

        RowLayout {
            visible: !root.isCurrentMonth
            Layout.fillWidth: true

            Item { Layout.fillWidth: true }
            Rectangle {
                implicitWidth: todayLbl.implicitWidth + 12
                implicitHeight: 18
                radius: (root.pal.controlRadius !== undefined ? root.pal.controlRadius : (root.pal.cornerRadius || 0))
                color: todayM.containsMouse ? root.pal.primary : root.alpha(root.pal.primary, 0.18)
                border.width: 1
                border.color: root.pal.primary

                Text {
                    id: todayLbl
                    anchors.centerIn: parent
                    text: "Jump to Today"
                    color: todayM.containsMouse ? root.pal.on_primary : root.pal.foreground
                    font.family: root.pal.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(9) : 9)
                    font.bold: true
                }
                MouseArea {
                    id: todayM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.jumpToday()
                }
            }
        }

        GridLayout {
            Layout.fillWidth: true
            columns: 7
            columnSpacing: 2

            Repeater {
                model: root.weekdays
                delegate: Text {
                    required property string modelData
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: modelData
                    color: root.pal.outline
                    font.family: root.pal.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(9) : 9)
                    font.bold: true
                }
            }
        }

        GridLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            columns: 7
            columnSpacing: 2
            rowSpacing: 2

            Repeater {
                model: root.dayCells
                delegate: Rectangle {
                    id: dayCell
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: (root.pal.controlRadius !== undefined ? root.pal.controlRadius : (root.pal.cornerRadius || 0))
                    color: modelData.isToday ? root.pal.primary : "transparent"

                    Text {
                        anchors.centerIn: parent
                        text: dayCell.modelData.d > 0 ? String(dayCell.modelData.d) : ""
                        color: dayCell.modelData.isToday ? root.pal.on_primary : root.pal.foreground
                        font.family: root.pal.fontFamily
                        font.pixelSize: root.expanded ? 11 : 10
                        font.bold: dayCell.modelData.isToday
                    }
                }
            }
        }
    }
}
