import QtQuick
import ".."

// One notification card:
// - Ordinary notifications use the SwayNC-inspired stacked layout (260px wide, 4px accent bar).
// - Volume / brightness / mic OSD notifications render as a sleek single-row bar
//   with icon, progress bar, and percentage readout.
// - Supports Notifications 2.0 safe markup (<b>, <i>, <u>, <a>, <br>) and inline reply.
//
// The card is dumb: it renders model roles and emits signals. NotificationDaemon owns
// the Notification objects and decides what each signal does.
Rectangle {
    id: card

    // Model roles supplied by NotificationDaemon's ListModel.
    required property int eid
    required property int rev
    required property string key
    required property string summary
    required property string body
    required property string icon
    required property string glyph
    property string appIcon: ""
    property string image: ""
    required property int urgency               // 0 low, 1 normal, 2 critical
    required property real value                // 0-100 for OSD / countdown cards, -1 when there is no progress bar
    required property int timeout               // ms, 0 = stays until dismissed
    required property string actions            // JSON: [{id, text}]
    required property bool hasInlineReply
    required property string inlineReplyPlaceholder

    signal expired()
    signal dismissed()
    signal activated()
    signal actionInvoked(string identifier)
    signal replySubmitted(string text)

    readonly property string fontFamily: Theme.fontFamily
    readonly property int fontPx: Theme.fontSize

    readonly property string keyLower: String(key || "").toLowerCase()
    readonly property string summaryLower: String(summary || "").toLowerCase()
    readonly property string primaryIconSource: appIcon.length > 0 ? appIcon : icon
    readonly property string mediaImageSource: (appIcon.length > 0 && image.length > 0 && image !== appIcon) ? image : ""
    readonly property bool hasMediaThumb: !isPetiteOsd && mediaImageSource.length > 0 && mediaThumbImg.status === Image.Ready
    readonly property bool hasValue: value >= 0
    readonly property bool hasIcon: (primaryIconSource.length > 0 && cardIconImg.status !== Image.Error) || glyph.length > 0
    readonly property var actionList: {
        try { return JSON.parse(actions); } catch (e) { return []; }
    }
    readonly property bool hasActions: actionList.length > 0

    readonly property bool isPetiteOsd: !hasActions && !hasInlineReply && (
        (hasValue && (
            keyLower === "volume" || keyLower === "brightness" || keyLower === "backlight" ||
            keyLower === "audio" || keyLower === "mic" || keyLower === "microphone" ||
            summaryLower.includes("volume") || summaryLower.includes("brightness") || summaryLower.includes("backlight")
        )) ||
        summaryLower === "volume" || summaryLower === "brightness"
    )
    readonly property bool isMutedOsd: isPetiteOsd && (
        String(body || "").toLowerCase().includes("muted") ||
        (hasValue && value <= 0 && summaryLower.includes("volume"))
    )

    readonly property int cardWidth: isPetiteOsd ? 256 : (hasInlineReply ? 286 : 260)
    readonly property int petiteHeight: 50
    readonly property int borderPx: 1
    readonly property int accentPx: 4
    readonly property int pad: 16
    readonly property int iconBox: 64
    readonly property int rowMin: 70
    readonly property int barGap: 14
    readonly property int barHeight: 8
    readonly property int replyHeight: 30

    // low = muted, normal = accent, critical = error (swaync: .low / .normal / .critical)
    readonly property color accent: isMutedOsd ? Theme.outline
                                  : urgency === 2 ? Theme.error
                                  : urgency === 0 ? Theme.color8
                                  : Theme.primary

    readonly property int contentTop: borderPx + pad
    readonly property int textX: hasIcon ? 98 : accentPx + pad
    readonly property int rowHeight: Math.max(hasIcon ? rowMin : 0, textCol.implicitHeight)
    readonly property int thumbHeight: 112
    readonly property int afterThumbY: contentTop + rowHeight + (hasMediaThumb ? 10 + thumbHeight : 0)
    readonly property int afterBarY: afterThumbY + (hasValue ? barGap + barHeight : 0)
    readonly property int afterActionsY: afterBarY + (hasActions ? 10 + Math.max(28, actionsFlow.implicitHeight) : 0)

    function _escapeTextSegment(seg) {
        const s = String(seg || "");
        // Decode standard XML entities first so pre-escaped app text does not double-escape,
        // then escape all HTML metacharacters and convert newlines to <br>.
        const decoded = s
            .replace(/&lt;/gi, "<")
            .replace(/&gt;/gi, ">")
            .replace(/&quot;/gi, "\"")
            .replace(/&apos;/gi, "'")
            .replace(/&amp;/gi, "&");
        return decoded
            .replace(/&/g, "&amp;")
            .replace(/</g, "&lt;")
            .replace(/>/g, "&gt;")
            .replace(/"/g, "&quot;")
            .replace(/\r\n|\r|\n/g, "<br>");
    }

    function formatSafeMarkup(raw) {
        const src = String(raw || "");
        if (src.length === 0) return "";
        const tagRe = /<[^>]*>/g;
        let out = "";
        let lastIdx = 0;
        const stack = [];
        let m;

        while ((m = tagRe.exec(src)) !== null) {
            if (m.index > lastIdx) {
                out += _escapeTextSegment(src.slice(lastIdx, m.index));
            }
            const token = m[0];
            lastIdx = m.index + token.length;

            if (/^<\s*br\s*\/?\s*>$/i.test(token)) {
                out += "<br>";
                continue;
            }

            const fmtMatch = token.match(/^<\s*(\/?)\s*(b|i|u)\s*>$/i);
            if (fmtMatch) {
                const isClose = fmtMatch[1] === "/";
                const tag = fmtMatch[2].toLowerCase();
                if (!isClose) {
                    stack.push(tag);
                    out += "<" + tag + ">";
                } else {
                    const idx = stack.lastIndexOf(tag);
                    if (idx >= 0) {
                        while (stack.length > idx) {
                            out += "</" + stack.pop() + ">";
                        }
                    } else {
                        out += _escapeTextSegment(token);
                    }
                }
                continue;
            }

            const aOpen = token.match(/^<\s*a\s+[^>]*href\s*=\s*(?:"(https?:\/\/[^"<>]+)"|'(https?:\/\/[^'<>]+)')[^>]*>$/i);
            if (aOpen) {
                const hrefRaw = String(aOpen[1] || aOpen[2] || "").trim();
                const hrefSafe = hrefRaw
                    .replace(/&amp;/gi, "&")
                    .replace(/&/g, "&amp;")
                    .replace(/"/g, "&quot;")
                    .replace(/</g, "&lt;")
                    .replace(/>/g, "&gt;");
                stack.push("a");
                out += "<a href=\"" + hrefSafe + "\">";
                continue;
            }

            if (/^<\s*\/\s*a\s*>$/i.test(token)) {
                const idx = stack.lastIndexOf("a");
                if (idx >= 0) {
                    while (stack.length > idx) {
                        out += "</" + stack.pop() + ">";
                    }
                } else {
                    out += _escapeTextSegment(token);
                }
                continue;
            }

            // Escape any non-whitelisted tag literally.
            out += _escapeTextSegment(token);
        }

        if (lastIdx < src.length) {
            out += _escapeTextSegment(src.slice(lastIdx));
        }

        while (stack.length > 0) {
            out += "</" + stack.pop() + ">";
        }
        return out;
    }

    function submitReply() {
        const txt = replyInput.text.trim();
        if (txt.length === 0) return;
        replyInput.text = "";
        card.replySubmitted(txt);
    }

    width: cardWidth
    implicitWidth: cardWidth
    implicitHeight: isPetiteOsd
                    ? petiteHeight
                    : (afterActionsY
                       + (hasInlineReply ? 10 + replyHeight : 0)
                       + pad + borderPx)
    height: implicitHeight

    color: Theme.surface
    radius: Theme.popupRadius
    border.width: Theme.popupBorderWidth
    border.color: Theme.popupBorderColor

    // Smooth entrance animation without shifting Column layout geometry.
    property bool entered: false
    opacity: entered ? 1.0 : 0.0
    Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
    transform: Translate {
        y: card.entered ? 0 : 8
        Behavior on y { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    }
    Component.onCompleted: Qt.callLater(() => card.entered = true)

    // A repeated notification with the same sync key updates this card in place;
    // start the countdown again.
    onRevChanged: if (!hover.hovered && !replyInput.activeFocus) expiry.restart()

    Timer {
        id: expiry
        interval: card.timeout
        running: card.timeout > 0 && !hover.hovered && !replyInput.activeFocus
        repeat: false
        onTriggered: card.expired()
    }

    HoverHandler { id: hover }

    // Click: run the default action / focus source app and dismiss. Right click: dismiss.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: bodyText.hoveredLink.length > 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: (mouse) => {
            if (mouse.button === Qt.RightButton) card.dismissed();
            else card.activated();
        }
    }

    // Accent bar, drawn over the left border.
    Rectangle {
        z: 2
        x: 0
        y: 0
        width: card.accentPx
        height: parent.height
        radius: card.radius
        color: card.accent
    }

    // ------------------------------------------------------------------ Petite OSD Layout
    // Single-row OSD pill for volume & brightness: crisp icon, progress bar, and level readout.
    Item {
        visible: card.isPetiteOsd
        anchors.fill: parent

        readonly property bool showPct: card.hasValue || card.isMutedOsd
        readonly property int padX: 14
        readonly property int iconSize: 24
        readonly property int pctWidth: showPct ? 38 : 0
        readonly property int pctGap: showPct ? 10 : 0
        readonly property int barLeft: card.accentPx + padX + (card.hasIcon ? iconSize + 12 : 0)
        readonly property int barRight: card.borderPx + padX + pctWidth + pctGap

        Image {
            visible: card.icon.length > 0
            x: card.accentPx + parent.padX
            anchors.verticalCenter: parent.verticalCenter
            width: parent.iconSize
            height: parent.iconSize
            source: card.icon
            sourceSize: Qt.size(parent.iconSize * 2, parent.iconSize * 2)
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            cache: false
            smooth: true
        }

        Text {
            visible: card.glyph.length > 0 && card.icon.length === 0
            x: card.accentPx + parent.padX
            anchors.verticalCenter: parent.verticalCenter
            width: parent.iconSize
            height: parent.iconSize
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: card.glyph
            font.family: card.fontFamily
            font.pixelSize: Theme.sf(20)
            color: card.isMutedOsd ? Theme.outline
                 : card.urgency === 2 ? Theme.error
                 : (card.hasValue && card.value > 100 ? Theme.warning : Theme.foreground)
        }

        Rectangle {
            x: parent.barLeft
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(40, card.width - parent.barRight - x)
            height: 8
            radius: Config.cornerRadius
            color: Theme.alpha(Theme.foreground, 0.16)

            Rectangle {
                readonly property real pct: card.isMutedOsd ? 0 : (card.hasValue ? Math.max(0, Math.min(100, card.value)) : 0)
                width: Math.round(parent.width * pct / 100)
                height: parent.height
                radius: parent.radius
                color: card.urgency === 2 ? Theme.error
                     : (card.hasValue && card.value > 100 ? Theme.warning : Theme.primary)
                Behavior on width { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }
            }
        }

        Text {
            visible: parent.showPct
            x: card.width - card.borderPx - parent.padX - width
            anchors.verticalCenter: parent.verticalCenter
            width: parent.pctWidth
            horizontalAlignment: Text.AlignRight
            text: card.isMutedOsd ? "MUTE" : (Math.round(Math.max(0, card.value)) + "%")
            font.family: card.fontFamily
            font.pixelSize: Theme.sf(12)
            font.weight: Font.DemiBold
            color: card.isMutedOsd ? Theme.outline
                 : card.urgency === 2 ? Theme.error
                 : (card.hasValue && card.value > 100 ? Theme.warning : Theme.alpha(Theme.foreground, 0.9))
        }
    }

    // ------------------------------------------------------------------ Standard Notification Layout
    Image {
        id: cardIconImg
        visible: !card.isPetiteOsd && card.primaryIconSource.length > 0 && status === Image.Ready
        x: 25
        y: card.contentTop + Math.round((card.rowMin - card.iconBox) / 2)
        width: card.iconBox
        height: card.iconBox
        source: card.primaryIconSource
        // Rasterise at 2x so SVGs stay sharp at fractional monitor scales.
        sourceSize: Qt.size(card.iconBox * 2, card.iconBox * 2)
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        cache: false
        smooth: true
    }

    Text {
        visible: !card.isPetiteOsd && card.glyph.length > 0 && !cardIconImg.visible
        x: 25
        y: card.contentTop + Math.round((card.rowMin - card.iconBox) / 2)
        width: card.iconBox
        height: card.iconBox
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        text: card.glyph
        font.family: card.fontFamily
        font.pixelSize: Theme.sf(42)
        color: card.urgency === 2 ? Theme.error : Theme.foreground
    }

    Column {
        id: textCol
        visible: !card.isPetiteOsd
        x: card.textX
        y: card.contentTop + Math.round((card.rowHeight - height) / 2)
        width: card.width - card.borderPx - card.pad - card.textX
        spacing: 4

        Text {
            width: parent.width
            text: card.summary
            visible: text.length > 0
            textFormat: Text.PlainText
            elide: Text.ElideRight
            maximumLineCount: 1
            font.family: card.fontFamily
            font.pixelSize: card.fontPx
            font.weight: Font.DemiBold
            color: Theme.foreground
        }

        Text {
            id: bodyText
            width: parent.width
            text: card.formatSafeMarkup(card.body)
            visible: card.body.length > 0
            textFormat: Text.StyledText
            linkColor: Theme.primary
            wrapMode: Text.Wrap
            elide: Text.ElideRight
            maximumLineCount: 6
            font.family: card.fontFamily
            font.pixelSize: card.fontPx
            color: Theme.alpha(Theme.foreground, 0.85)
            onLinkActivated: (url) => {
                if (/^https?:\/\//i.test(url)) Qt.openUrlExternally(url);
            }
        }
    }

    // Media / image thumbnail when notification supplies both an appIcon and an image.
    Rectangle {
        visible: card.hasMediaThumb
        x: card.accentPx + card.pad
        y: card.contentTop + card.rowHeight + 10
        width: card.width - card.borderPx - card.pad - x
        height: card.thumbHeight
        radius: Config.cornerRadius
        color: Theme.surface_variant
        border.width: 1
        border.color: Theme.outline_variant
        clip: true

        Image {
            id: mediaThumbImg
            anchors.fill: parent
            source: card.mediaImageSource
            sourceSize: Qt.size(parent.width * 2, card.thumbHeight * 2)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            smooth: true
        }
    }

    // Progress bar for non-petite cards with a progress value (e.g. battery countdowns).
    Rectangle {
        visible: !card.isPetiteOsd && card.hasValue
        x: card.accentPx + card.pad
        y: card.afterThumbY + card.barGap
        width: card.width - card.borderPx - card.pad - x
        height: card.barHeight
        radius: Config.cornerRadius
        color: Theme.alpha(Theme.foreground, 0.16)

        Rectangle {
            width: Math.round(parent.width * Math.max(0, Math.min(100, card.value)) / 100)
            height: parent.height
            radius: parent.radius
            color: card.urgency === 2 ? Theme.error : Theme.primary
            Behavior on width { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }
        }
    }

    // Action buttons (swaync: .action-button). Flow wraps 3+ or long buttons cleanly.
    Flow {
        id: actionsFlow
        visible: !card.isPetiteOsd && card.hasActions
        x: card.accentPx + card.pad
        y: card.afterBarY + 10
        width: card.width - card.borderPx - card.pad - x
        spacing: 6

        Repeater {
            model: card.actionList
            delegate: Rectangle {
                id: btn
                required property var modelData
                height: 28
                width: Math.min(actionsFlow.width, btnText.implicitWidth + 20)
                radius: Config.cornerRadius
                color: Theme.alpha(Theme.primary, btnArea.containsMouse ? 0.3 : 0.15)
                border.width: 1
                border.color: Theme.alpha(Theme.primary, 0.35)

                Text {
                    id: btnText
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, parent.width - 12)
                    elide: Text.ElideRight
                    text: btn.modelData.text
                    textFormat: Text.PlainText
                    font.family: card.fontFamily
                    font.pixelSize: card.fontPx
                    color: Theme.foreground
                }

                MouseArea {
                    id: btnArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: card.actionInvoked(btn.modelData.id)
                }
            }
        }
    }

    // Inline Reply bar (Notifications 2.0)
    Row {
        id: replyRow
        visible: !card.isPetiteOsd && card.hasInlineReply
        x: card.accentPx + card.pad
        y: card.afterActionsY + 10
        width: card.width - card.borderPx - card.pad - x
        height: card.replyHeight
        spacing: 6

        Rectangle {
            width: Math.max(60, parent.width - replySendBtn.width - parent.spacing)
            height: parent.height
            radius: Config.cornerRadius
            color: Theme.surface_variant
            border.width: 1
            border.color: replyInput.activeFocus ? Theme.primary : Theme.outline_variant
            clip: true

            TextInput {
                id: replyInput
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                verticalAlignment: TextInput.AlignVCenter
                selectByMouse: true
                clip: true
                font.family: card.fontFamily
                font.pixelSize: Math.max(10, card.fontPx - 1)
                color: Theme.foreground
                selectionColor: Theme.primary
                selectedTextColor: Theme.on_primary
                onAccepted: card.submitReply()
                Keys.onEscapePressed: replyInput.focus = false
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 8
                anchors.right: parent.right
                anchors.rightMargin: 8
                elide: Text.ElideRight
                visible: replyInput.text.length === 0
                text: card.inlineReplyPlaceholder.length > 0 ? card.inlineReplyPlaceholder : "Reply…"
                font.family: card.fontFamily
                font.pixelSize: Math.max(10, card.fontPx - 1)
                color: Theme.on_surface_variant
            }
        }

        Rectangle {
            id: replySendBtn
            readonly property bool canSend: replyInput.text.trim().length > 0
            width: 48
            height: parent.height
            radius: Config.cornerRadius
            opacity: canSend ? 1.0 : 0.5
            color: canSend ? (replySendM.containsMouse ? Qt.lighter(Theme.primary, 1.1) : Theme.primary) : Theme.surface_variant
            border.width: 1
            border.color: canSend ? Theme.primary : Theme.outline_variant

            Text {
                anchors.centerIn: parent
                text: "Send"
                font.family: card.fontFamily
                font.pixelSize: Theme.sf(10)
                font.bold: true
                color: replySendBtn.canSend ? Theme.on_primary : Theme.on_surface_variant
            }

            MouseArea {
                id: replySendM
                anchors.fill: parent
                enabled: replySendBtn.canSend
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: card.submitReply()
            }
        }
    }

    // Close button, only while hovered (swaync shows one too).
    Text {
        visible: !card.isPetiteOsd && hover.hovered
        z: 3
        x: card.width - card.borderPx - 8 - width
        y: card.borderPx + 6
        text: "×"
        font.family: card.fontFamily
        font.pixelSize: card.fontPx + 5
        color: Theme.alpha(Theme.foreground, closeArea.containsMouse ? 1.0 : 0.5)

        MouseArea {
            id: closeArea
            anchors.fill: parent
            anchors.margins: -6
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: card.dismissed()
        }
    }
}
