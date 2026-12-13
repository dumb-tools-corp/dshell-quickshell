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

    property string editingQuad: ""
    readonly property bool _wantsFocus: editingQuad.length > 0 || matrixHover.hovered
    on_WantsFocusChanged: if (api) api.setWantsKeyboardFocus(_wantsFocus)

    function releaseFocus() {
        editingQuad = "";
        if (api) api.setWantsKeyboardFocus(false);
    }

    readonly property var cfgDefaults: {
        const _r = _rev;
        return {
            q0: api ? String(api.getSetting("q0", "Ship critical fix") || "Ship critical fix") : "Ship critical fix",
            q1: api ? String(api.getSetting("q1", "Deep design spec") || "Deep design spec") : "Deep design spec",
            q2: api ? String(api.getSetting("q2", "Sync follow-up") || "Sync follow-up") : "Sync follow-up",
            q3: api ? String(api.getSetting("q3", "Low-value pings") || "Low-value pings") : "Low-value pings"
        };
    }
    readonly property string _cfgSig: cfgDefaults.q0 + "|" + cfgDefaults.q1 + "|" + cfgDefaults.q2 + "|" + cfgDefaults.q3

    property var quadItems: ({ q0: "Ship critical fix", q1: "Deep design spec", q2: "Sync follow-up", q3: "Low-value pings" })
    property var quadDone: ({})
    property bool _loaded: false
    property string _lastCfgSig: ""

    function persistMatrix() {
        if (api) {
            api.setData("matrix", { items: root.quadItems, done: root.quadDone });
        }
    }

    function loadMatrix() {
        if (!api) return;
        const saved = api.getData("matrix", null);
        if (saved && typeof saved === "object") {
            if (saved.items && typeof saved.items === "object") {
                root.quadItems = Object.assign({}, root.cfgDefaults, saved.items);
                root.quadDone = (saved.done && typeof saved.done === "object") ? saved.done : ({});
            } else if (saved.q0 !== undefined || saved.q1 !== undefined || saved.q2 !== undefined || saved.q3 !== undefined) {
                root.quadItems = Object.assign({}, root.cfgDefaults, saved);
                const d = api.getData("done", null);
                root.quadDone = (d && typeof d === "object") ? d : ({});
            } else {
                root.quadItems = Object.assign({}, root.cfgDefaults);
                root.quadDone = ({});
            }
        } else {
            const legItems = api.getData("items", null);
            const legDone = api.getData("done", null);
            root.quadItems = (legItems && typeof legItems === "object")
                ? Object.assign({}, root.cfgDefaults, legItems)
                : Object.assign({}, root.cfgDefaults);
            root.quadDone = (legDone && typeof legDone === "object") ? legDone : ({});
        }
        root._lastCfgSig = root._cfgSig;
        root._loaded = true;
    }

    function toggleQuad(k) {
        const next = Object.assign({}, quadDone);
        next[k] = !next[k];
        quadDone = next;
        persistMatrix();
    }

    function updateQuadText(k, txt) {
        const next = Object.assign({}, quadItems);
        next[k] = String(txt || "").trim();
        quadItems = next;
        persistMatrix();
        editingQuad = "";
    }

    on_CfgSigChanged: {
        if (root._loaded && root._lastCfgSig.length > 0 && root._cfgSig !== root._lastCfgSig) {
            root._lastCfgSig = root._cfgSig;
            root.quadItems = Object.assign({}, root.cfgDefaults);
            persistMatrix();
        } else {
            root._lastCfgSig = root._cfgSig;
        }
    }
    onWidgetApiChanged: {
        loadMatrix();
        if (api) api.setWantsKeyboardFocus(_wantsFocus);
    }
    on_RevChanged: if (!root._loaded) loadMatrix()
    Component.onCompleted: loadMatrix()

    readonly property var quads: [
        { k: "q0", title: "DO NOW",    c: root.pal.error },
        { k: "q1", title: "SCHEDULE",  c: root.pal.primary },
        { k: "q2", title: "DELEGATE",  c: root.pal.warning },
        { k: "q3", title: "ELIMINATE", c: root.pal.outline }
    ]

    HoverHandler { id: matrixHover }

    GridLayout {
        anchors.fill: parent
        anchors.margins: 10
        columns: 2
        columnSpacing: 6
        rowSpacing: 6

        Repeater {
            model: root.quads
            delegate: Rectangle {
                id: qBox
                required property var modelData
                readonly property bool isDone: !!(root.quadDone && root.quadDone[qBox.modelData.k])
                readonly property bool isEditing: root.editingQuad === qBox.modelData.k

                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
                color: root.alpha(qBox.modelData.c, qBox.isDone ? 0.06 : 0.14)
                border.width: qBox.isEditing ? 1.5 : 1
                border.color: qBox.isEditing ? root.pal.primary : root.alpha(qBox.modelData.c, qBox.isDone ? 0.25 : 0.55)

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Text {
                            text: qBox.modelData.title
                            color: qBox.modelData.c
                            font.family: root.pal.fontFamily
                            font.pixelSize: (root.widgetApi ? root.widgetApi.sf(9) : 9)
                            font.bold: true
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: "󰏫"
                            color: editM.containsMouse ? root.pal.primary : root.pal.outline
                            font.family: root.pal.fontFamily
                            font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                            MouseArea {
                                id: editM
                                anchors.fill: parent
                                anchors.margins: -4
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.editingQuad = qBox.isEditing ? "" : qBox.modelData.k;
                                    if (root.editingQuad === qBox.modelData.k) Qt.callLater(() => qIn.forceActiveFocus());
                                }
                            }
                        }
                        Text {
                            text: qBox.isDone ? "󰄲" : "󰄱"
                            color: qBox.modelData.c
                            font.family: root.pal.fontFamily
                            font.pixelSize: (root.widgetApi ? root.widgetApi.sf(12) : 12)
                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -4
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.toggleQuad(qBox.modelData.k)
                            }
                        }
                    }

                    Text {
                        visible: !qBox.isEditing
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        text: String((root.quadItems && root.quadItems[qBox.modelData.k]) || "Click 󰏫 to edit…")
                        wrapMode: Text.Wrap
                        elide: Text.ElideRight
                        font.strikeout: qBox.isDone
                        color: qBox.isDone ? root.pal.outline : root.pal.foreground
                        font.family: root.pal.fontFamily
                        font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.toggleQuad(qBox.modelData.k)
                            onDoubleClicked: {
                                root.editingQuad = qBox.modelData.k;
                                Qt.callLater(() => qIn.forceActiveFocus());
                            }
                        }
                    }

                    Rectangle {
                        visible: qBox.isEditing
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: (root.pal.controlRadius !== undefined ? root.pal.controlRadius : (root.pal.cornerRadius || 0))
                        color: root.alpha(root.pal.surface, 0.9)
                        border.width: 1
                        border.color: root.pal.primary

                        TextInput {
                            id: qIn
                            anchors.fill: parent
                            anchors.margins: 4
                            text: String((root.quadItems && root.quadItems[qBox.modelData.k]) || "")
                            color: root.pal.foreground
                            font.family: root.pal.fontFamily
                            font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                            wrapMode: TextInput.Wrap
                            selectByMouse: true
                            clip: true
                            onAccepted: root.updateQuadText(qBox.modelData.k, text)
                            onEditingFinished: if (qBox.isEditing) root.updateQuadText(qBox.modelData.k, text)
                            Keys.onEscapePressed: root.editingQuad = ""
                        }
                    }
                }
            }
        }
    }
}
