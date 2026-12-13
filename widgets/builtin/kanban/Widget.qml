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

    readonly property var cols: {
        const _r = _rev;
        const c1 = api ? String(api.getSetting("col1", "Todo") || "Todo") : "Todo";
        const c2 = api ? String(api.getSetting("col2", "Doing") || "Doing") : "Doing";
        const c3 = api ? String(api.getSetting("col3", "Done") || "Done") : "Done";
        return [c1, c2, c3];
    }

    property var cards: [
        { text: "Review PRs", col: 0 },
        { text: "Polish UI", col: 1 },
        { text: "Ship update", col: 2 }
    ]
    property bool _loaded: false

    readonly property bool _wantsFocus: cardIn.activeFocus || inHover.hovered
    on_WantsFocusChanged: if (api) api.setWantsKeyboardFocus(_wantsFocus)

    function releaseFocus() {
        cardIn.focus = false;
        if (api) api.setWantsKeyboardFocus(false);
    }

    function loadBoard() {
        if (!api) return;
        let saved = api.getData("board", null);
        if (!Array.isArray(saved)) {
            saved = api.getData("cards", null);
        }
        if (Array.isArray(saved)) {
            root.cards = saved;
        }
        root._loaded = true;
    }

    function save(next) {
        cards = next;
        if (api) api.setData("board", next);
    }

    function addCard() {
        const t = cardIn.text.trim();
        if (!t.length) return;
        const next = cards.slice();
        next.unshift({ text: t, col: 0 });
        cardIn.text = "";
        save(next);
    }

    function advanceCard(idx) {
        if (idx < 0 || idx >= cards.length) return;
        const next = cards.slice();
        next[idx] = { text: next[idx].text, col: (next[idx].col + 1) % 3 };
        save(next);
    }

    function removeCard(idx) {
        save(cards.filter((_, i) => i !== idx));
    }

    function cardsIn(c) {
        const out = [];
        for (let i = 0; i < cards.length; i++) {
            if (cards[i] && cards[i].col === c) out.push({ text: cards[i].text, idx: i });
        }
        return out;
    }

    onWidgetApiChanged: {
        loadBoard();
        if (api) api.setWantsKeyboardFocus(_wantsFocus);
    }
    on_RevChanged: if (!root._loaded) loadBoard()
    Component.onCompleted: loadBoard()

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 24
                radius: (root.pal.controlRadius !== undefined ? root.pal.controlRadius : (root.pal.cornerRadius || 0))
                color: root.alpha(root.pal.surface_variant, 0.75)
                border.width: 1
                border.color: cardIn.activeFocus ? root.pal.primary : root.pal.outline_variant
                HoverHandler { id: inHover }
                TextInput {
                    id: cardIn
                    anchors.fill: parent
                    anchors.leftMargin: 7
                    anchors.rightMargin: 7
                    verticalAlignment: Text.AlignVCenter
                    color: root.pal.foreground
                    font.family: root.pal.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                    selectByMouse: true
                    clip: true
                    onAccepted: root.addCard()
                    Keys.onEscapePressed: cardIn.focus = false
                    Text {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        visible: cardIn.text.length === 0
                        text: "New card…"
                        color: root.pal.outline
                        font: cardIn.font
                    }
                }
            }

            Rectangle {
                Layout.preferredWidth: 24
                Layout.preferredHeight: 24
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
                    onClicked: root.addCard()
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 6

            Repeater {
                model: 3
                delegate: Rectangle {
                    id: colBox
                    required property int index
                    readonly property var items: root.cardsIn(colBox.index)
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
                    color: root.alpha(root.pal.surface_variant, 0.45)
                    border.width: 1
                    border.color: root.pal.outline_variant

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 6
                        spacing: 5

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                Layout.fillWidth: true
                                text: root.cols[colBox.index]
                                elide: Text.ElideRight
                                color: colBox.index === 1 ? root.pal.primary : (colBox.index === 2 ? root.pal.success : root.pal.on_surface_variant)
                                font.family: root.pal.fontFamily
                                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(9) : 9)
                                font.bold: true
                            }
                            Text {
                                text: String(colBox.items.length)
                                color: root.pal.outline
                                font.family: root.pal.fontFamily
                                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(9) : 9)
                            }
                        }

                        ListView {
                            id: colList
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            spacing: 4
                            model: colBox.items
                            delegate: Rectangle {
                                id: cItem
                                required property var modelData
                                width: colList.width
                                height: 26
                                radius: (root.pal.controlRadius !== undefined ? root.pal.controlRadius : (root.pal.cornerRadius || 0))
                                color: cM.containsMouse ? root.alpha(root.pal.primary, 0.16) : root.pal.surface
                                border.width: 1
                                border.color: root.pal.outline_variant

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 6
                                    anchors.rightMargin: 4
                                    spacing: 4
                                    Text {
                                        Layout.fillWidth: true
                                        text: String(cItem.modelData.text || "")
                                        elide: Text.ElideRight
                                        color: root.pal.foreground
                                        font.family: root.pal.fontFamily
                                        font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                                    }
                                    Text {
                                        text: "×"
                                        color: rmM.containsMouse ? root.pal.error : root.pal.outline
                                        font.family: root.pal.fontFamily
                                        font.pixelSize: (root.widgetApi ? root.widgetApi.sf(11) : 11)
                                        MouseArea {
                                            id: rmM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.removeCard(cItem.modelData.idx)
                                        }
                                    }
                                }

                                MouseArea {
                                    id: cM
                                    anchors.fill: parent
                                    anchors.rightMargin: 16
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.advanceCard(cItem.modelData.idx)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
