import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property var widgetApi: null
    property var widgetMeta: null

    readonly property var api: root.widgetApi
    readonly property int _rev: api ? api.revision : 0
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

    readonly property var decks: ({
        "Arch & Hyprland": [
            { q: "List orphan packages on Arch?", a: "pacman -Qtdq" },
            { q: "Inspect active Hyprland windows JSON?", a: "hyprctl clients -j" },
            { q: "Reload Hyprland config cleanly?", a: "hyprctl reload" },
            { q: "Check failed systemd units?", a: "systemctl --failed" },
            { q: "Find which package owns a file?", a: "pacman -Qo /path/to/file" },
            { q: "List Quickshell IPC endpoints?", a: "qs ipc show" }
        ],
        "Git Commands": [
            { q: "Undo last commit keeping staged changes?", a: "git reset --soft HEAD~1" },
            { q: "Apply a single commit from another branch?", a: "git cherry-pick <sha>" },
            { q: "Search commit diffs for a string?", a: "git log -S \"needle\"" },
            { q: "Stash including untracked files?", a: "git stash -u" },
            { q: "Interactive rebase last 3 commits?", a: "git rebase -i HEAD~3" }
        ],
        "Vim Motions": [
            { q: "Delete inside quotes?", a: "di\"" },
            { q: "Jump to matching bracket?", a: "%" },
            { q: "Center cursor line on screen?", a: "zz" },
            { q: "Repeat last change?", a: "." },
            { q: "Change inside word?", a: "ciw" }
        ]
    })

    readonly property string deckName: {
        const _r = root._rev;
        const chosen = root.api ? String(root.api.getSetting("deck", "Arch & Hyprland") || "") : "Arch & Hyprland";
        return decks[chosen] ? chosen : "Arch & Hyprland";
    }
    onDeckNameChanged: {
        idx = 0;
        flipped = false;
    }

    readonly property var cards: decks[deckName] || decks["Arch & Hyprland"]
    property int idx: 0
    property bool flipped: false
    readonly property var currentCard: cards[idx % cards.length]

    readonly property string headerBadgeText: ((root.idx % root.cards.length) + 1) + "/" + root.cards.length
    readonly property color headerBadgeColor: root.pal.primary

    function nextCard() {
        flipped = false;
        idx = (idx + 1) % cards.length;
    }

    function prevCard() {
        flipped = false;
        idx = (idx - 1 + cards.length) % cards.length;
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
            color: root.flipped ? root.alpha(root.pal.primary, 0.14) : root.alpha(root.pal.surface_variant, 0.72)
            border.width: 1
            border.color: root.flipped ? root.pal.primary : root.pal.outline_variant

            Column {
                anchors.centerIn: parent
                width: parent.width - 20
                spacing: 6

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.flipped ? "ANSWER" : root.deckName.toUpperCase()
                    color: root.flipped ? root.pal.primary : root.pal.on_surface_variant
                    font.family: root.pal.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(9) : 9)
                    font.bold: true
                    font.letterSpacing: 1
                }

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    text: root.flipped ? root.currentCard.a : root.currentCard.q
                    color: root.pal.foreground
                    font.family: root.pal.fontFamily
                    font.pixelSize: root.flipped ? 13 : root.pal.fontSizeSmall
                    font.bold: root.flipped
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.flipped = !root.flipped
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                width: 32
                height: 24
                radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
                color: pM.containsMouse ? root.pal.surface_variant : "transparent"
                border.width: 1
                border.color: root.pal.outline_variant

                Text {
                    anchors.centerIn: parent
                    text: "󰅁"
                    color: root.pal.foreground
                    font.family: root.pal.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(12) : 12)
                }
                MouseArea {
                    id: pM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.prevCard()
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 24
                radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
                color: fM.containsMouse ? root.pal.primary : root.alpha(root.pal.primary, 0.18)
                border.width: 1
                border.color: root.pal.primary

                Text {
                    anchors.centerIn: parent
                    text: root.flipped ? "Show Question" : "Flip Card"
                    color: fM.containsMouse ? root.pal.on_primary : root.pal.foreground
                    font.family: root.pal.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                    font.bold: true
                }
                MouseArea {
                    id: fM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.flipped = !root.flipped
                }
            }

            Rectangle {
                width: 32
                height: 24
                radius: (root.pal.cardRadius !== undefined ? root.pal.cardRadius : (root.pal.cornerRadius || 0))
                color: nM.containsMouse ? root.pal.surface_variant : "transparent"
                border.width: 1
                border.color: root.pal.outline_variant

                Text {
                    anchors.centerIn: parent
                    text: "󰅂"
                    color: root.pal.foreground
                    font.family: root.pal.fontFamily
                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(12) : 12)
                }
                MouseArea {
                    id: nM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.nextCard()
                }
            }
        }
    }
}
