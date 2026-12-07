import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property var widgetApi: null
    property var widgetMeta: null

    readonly property var api: root.widgetApi
    readonly property bool expanded: api ? !!api.expanded : false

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

    readonly property var quotes: [
        { q: "Simplicity is prerequisite for reliability.", a: "Edsger W. Dijkstra" },
        { q: "Make it work, make it right, make it fast.", a: "Kent Beck" },
        { q: "Perfection is achieved not when there is nothing more to add, but when there is nothing left to take away.", a: "Antoine de Saint-Exupéry" },
        { q: "The details are not the details. They make the design.", a: "Charles Eames" },
        { q: "We are what we repeatedly do. Excellence, then, is not an act, but a habit.", a: "Will Durant" },
        { q: "Talk is cheap. Show me the code.", a: "Linus Torvalds" },
        { q: "First, solve the problem. Then, write the code.", a: "John Johnson" },
        { q: "Stay hungry, stay foolish.", a: "Stewart Brand" },
        { q: "Programs must be written for people to read, and only incidentally for machines to execute.", a: "Harold Abelson" },
        { q: "Good design is as little design as possible.", a: "Dieter Rams" },
        { q: "You do not rise to the level of your goals. You fall to the level of your systems.", a: "James Clear" },
        { q: "Premature optimization is the root of all evil.", a: "Donald Knuth" }
    ]

    property int idx: Math.floor((Date.now() / 86400000)) % quotes.length

    function shuffle() {
        idx = (idx + 1 + Math.floor(Math.random() * (quotes.length - 1))) % quotes.length;
    }

    // Header actions: left = Shuffle (action2), right = Copy (action1)
    readonly property string headerAction2Text: "󰒟"
    readonly property string headerActionText: "󰆏"

    function onHeaderAction2() {
        shuffle();
    }

    function onHeaderAction() {
        if (!api) return;
        const cur = root.quotes[root.idx];
        api.copy("\"" + cur.q + "\" — " + cur.a);
        api.notify("Quote copied");
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 8

        Text {
            Layout.fillWidth: true
            Layout.fillHeight: true
            text: "“" + root.quotes[root.idx].q + "”"
            wrapMode: Text.Wrap
            elide: Text.ElideRight
            verticalAlignment: Text.AlignVCenter
            color: root.pal.foreground
            font.family: root.pal.fontFamily
            font.pixelSize: root.expanded ? root.pal.fontSize : root.pal.fontSizeSmall
            font.italic: true
        }

        Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignRight
            text: "— " + root.quotes[root.idx].a
            color: root.pal.primary
            font.family: root.pal.fontFamily
            font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
            font.bold: true
        }
    }
}
