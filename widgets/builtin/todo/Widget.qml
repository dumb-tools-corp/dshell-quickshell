import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property var widgetApi: null
    property var widgetMeta: null

    readonly property var api: root.widgetApi
    readonly property int _rev: api ? api.revision : 0

    readonly property var pal: (api && api.theme) ? api.theme : ({
        foreground: "#eaeaea",
        surface: "#18181b",
        surface_variant: "#27272a",
        on_surface_variant: "#a1a1aa",
        primary: "#60a5fa",
        on_primary: "#09090b",
        secondary: "#818cf8",
        warning: "#f59e0b",
        error: "#ef4444",
        success: "#22c55e",
        outline: "#71717a",
        outline_variant: "#3f3f46",
        fontFamily: "monospace",
        fontSize: 12,
        fontSizeSmall: 11,
        fontScale: 1.0,
        cornerRadius: 4
    })

    function alpha(c, a) {
        return api ? api.alpha(c, a) : c;
    }

    readonly property string headerBadgeText: root.doneCount + "/" + root.tasks.length
    readonly property color headerBadgeColor: root.pal.primary

    property var tasks: [
        { text: "Review today's calendar", done: false },
        { text: "Organize desktop folders", done: false }
    ]
    property bool _loaded: false

    readonly property int doneCount: tasks.filter(t => t && t.done).length
    readonly property bool _wantsFocus: newTaskInput.activeFocus || taskInputHover.hovered
    on_WantsFocusChanged: if (api) api.setWantsKeyboardFocus(_wantsFocus)

    function releaseFocus() {
        newTaskInput.focus = false;
        if (api) api.setWantsKeyboardFocus(false);
    }

    function loadTasks() {
        if (!api) return;
        const saved = api.getData("items", null);
        if (Array.isArray(saved)) {
            root.tasks = saved;
        }
        root._loaded = true;
    }

    function persist(next) {
        tasks = next;
        if (api) api.setData("items", next);
    }

    function addTask() {
        const t = newTaskInput.text.trim();
        if (t.length === 0) return;
        const next = tasks.slice();
        next.unshift({ text: t, done: false });
        newTaskInput.text = "";
        persist(next);
    }

    function toggleTask(idx) {
        if (idx < 0 || idx >= tasks.length) return;
        const next = tasks.slice();
        next[idx] = { text: next[idx].text, done: !next[idx].done };
        persist(next);
    }

    function removeTask(idx) {
        const next = tasks.filter((_, i) => i !== idx);
        persist(next);
    }

    onWidgetApiChanged: {
        loadTasks();
        if (api) api.setWantsKeyboardFocus(_wantsFocus);
    }
    on_RevChanged: if (!root._loaded) loadTasks()
    Component.onCompleted: loadTasks()

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 7

        // Progress strip
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 4
            radius: 2
            color: root.pal.surface_variant
            Rectangle {
                width: root.tasks.length > 0 ? parent.width * (root.doneCount / root.tasks.length) : 0
                height: parent.height
                radius: 2
                color: root.pal.success
                Behavior on width { NumberAnimation { duration: 200 } }
            }
        }

        // Quick add input
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 26
                radius: (root.pal.controlRadius !== undefined ? root.pal.controlRadius : (root.pal.cornerRadius || 0))
                color: root.alpha(root.pal.surface_variant, 0.75)
                border.width: 1
                border.color: newTaskInput.activeFocus ? root.pal.primary : root.pal.outline_variant
                HoverHandler { id: taskInputHover }
                TextInput {
                    id: newTaskInput
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    verticalAlignment: Text.AlignVCenter
                    color: root.pal.foreground
                    font.family: root.pal.fontFamily
                    font.pixelSize: root.pal.fontSizeSmall
                    selectByMouse: true
                    clip: true
                    onAccepted: root.addTask()
                    Keys.onEscapePressed: newTaskInput.focus = false
                    Text {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        visible: newTaskInput.text.length === 0
                        text: "Add task…"
                        color: root.pal.outline
                        font: newTaskInput.font
                    }
                }
            }

            Rectangle {
                Layout.preferredWidth: 26
                Layout.preferredHeight: 26
                radius: (root.pal.controlRadius !== undefined ? root.pal.controlRadius : (root.pal.cornerRadius || 0))
                color: addM.containsMouse ? root.pal.primary : root.pal.surface_variant
                border.width: 1
                border.color: root.pal.outline_variant
                Text {
                    anchors.centerIn: parent
                    text: "+"
                    color: addM.containsMouse ? root.pal.on_primary : root.pal.foreground
                    font.family: root.pal.fontFamily
                    font.bold: true
                }
                MouseArea {
                    id: addM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.addTask()
                }
            }
        }

        ListView {
            id: taskList
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 4
            model: root.tasks
            delegate: Rectangle {
                id: tRow
                required property var modelData
                required property int index
                width: taskList.width
                height: 28
                radius: (root.pal.controlRadius !== undefined ? root.pal.controlRadius : (root.pal.cornerRadius || 0))
                color: root.alpha(root.pal.surface_variant, tRow.modelData.done ? 0.35 : 0.7)
                border.width: 1
                border.color: root.alpha(root.pal.outline_variant, 0.7)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 6
                    spacing: 8

                    Text {
                        text: tRow.modelData.done ? "󰄲" : "󰄱"
                        color: tRow.modelData.done ? root.pal.success : root.pal.on_surface_variant
                        font.family: root.pal.fontFamily
                        font.pixelSize: (root.widgetApi ? root.widgetApi.sf(14) : 14)
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.toggleTask(tRow.index)
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: String(tRow.modelData.text || "")
                        elide: Text.ElideRight
                        font.strikeout: !!tRow.modelData.done
                        color: tRow.modelData.done ? root.pal.outline : root.pal.foreground
                        font.family: root.pal.fontFamily
                        font.pixelSize: root.pal.fontSizeSmall
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.toggleTask(tRow.index)
                        }
                    }

                    Text {
                        text: "󰅖"
                        color: delM.containsMouse ? root.pal.error : root.pal.outline
                        font.family: root.pal.fontFamily
                        font.pixelSize: (root.widgetApi ? root.widgetApi.sf(11) : 11)
                        MouseArea {
                            id: delM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.removeTask(tRow.index)
                        }
                    }
                }
            }
        }
    }
}
