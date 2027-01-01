import QtQuick
import ".."
import "NotificationCardMarkup.js" as Markup

// One notification card:
// - Ordinary notifications use the SwayNC-inspired stacked layout with proportional typography,
//   urgency accent rail, hover quick actions (snooze/dismiss), and swipe-right to dismiss.
// - Volume / brightness / mic OSD notifications render as a sleek single-row bar
//   with icon, progress bar, and tabular percentage readout.
// - Supports Notifications 2.0 safe markup (<b>, <i>, <u>, <a>, <br>) and inline reply.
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
    property string appName: ""
    property string appIcon: ""
    property string image: ""
    required property int urgency               // 0 low, 1 normal, 2 critical
    required property real value                // 0-100+ for OSD / countdown cards, -1 when there is no progress bar
    required property int timeout               // ms, 0 = stays until dismissed
    required property string actions            // JSON: [{id, text}]
    required property bool hasInlineReply
    required property string inlineReplyPlaceholder
    property int stackCount: 1
    property bool stackExpanded: false

    signal expired()
    signal dismissed()
    signal activated()
    signal actionInvoked(string identifier)
    signal replySubmitted(string text)
    signal toggleStackRequested()
    signal snoozeAppRequested(string appName)

    readonly property string fontFamily: Theme.fontFamily
    readonly property string monoFontFamily: Theme.monoFontFamily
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

    readonly property int cardWidth: isPetiteOsd ? 264 : (hasInlineReply ? 336 : 324)
    readonly property int petiteHeight: 50
    readonly property int borderPx: 0
    readonly property int accentPx: 0
    readonly property int pad: 14
    readonly property int iconBox: 38
    readonly property int rowMin: 44
    readonly property int barGap: 10
    readonly property int barHeight: 6
    readonly property int replyHeight: 30

    // low = muted, normal = accent, critical = error
    readonly property color accent: isMutedOsd ? Theme.stroke1
                                  : urgency === 2 ? Theme.error
                                  : urgency === 0 ? Theme.fg3
                                  : Theme.compoundBrandFg

    readonly property int contentTop: borderPx + pad
    readonly property int contentLeft: borderPx + accentPx + pad
    readonly property int textX: hasIcon ? (contentLeft + iconBox + 12) : contentLeft
    readonly property int rowHeight: Math.max(hasIcon ? rowMin : 0, textCol.implicitHeight)
    readonly property int thumbHeight: 112
    readonly property int afterThumbY: contentTop + rowHeight + (hasMediaThumb ? 10 + thumbHeight : 0)
    readonly property int afterBarY: afterThumbY + (hasValue ? barGap + barHeight : 0)
    readonly property int afterActionsY: afterBarY + (hasActions ? 10 + Math.max(28, actionsFlow.implicitHeight) : 0)

    property bool entered: false
    property bool exiting: false
    property string _exitReason: ""
    property real _dragX: 0
    property bool _dragging: false
    property int _remainingMs: timeout
    property double _startedAtMs: 0
    readonly property bool expiryPaused: hover.hovered || replyInput.inputFocus || _dragging || exiting

    function _escapeTextSegment(seg) { return Markup.escapeTextSegment(seg); }
    function formatSafeMarkup(raw) { return Markup.formatSafeMarkup(raw); }

    function submitReply() {
        const txt = replyInput.text.trim();
        if (txt.length === 0) return;
        replyInput.text = "";
        card.replySubmitted(txt);
    }

    function startExpiryCountdown(ms) {
        expiry.stop();
        if (card.timeout <= 0 || card.exiting) {
            card._remainingMs = 0;
            return;
        }
        const rem = Math.max(100, Math.round(Number(ms) || card.timeout));
        card._remainingMs = rem;
        if (!card.expiryPaused) {
            card._startedAtMs = Date.now();
            expiry.interval = rem;
            expiry.restart();
        }
    }

    function beginExit(reason) {
        if (card.exiting) return;
        card.exiting = true;
        card._exitReason = String(reason || "dismissed");
        expiry.stop();
        exitTimer.restart();
    }

    onExpiryPausedChanged: {
        if (card.timeout <= 0 || card.exiting) return;
        if (card.expiryPaused) {
            if (expiry.running) {
                const elapsed = Math.max(0, Date.now() - card._startedAtMs);
                card._remainingMs = Math.max(1200, card._remainingMs - elapsed);
            }
            expiry.stop();
        } else {
            card.startExpiryCountdown(Math.max(1200, card._remainingMs));
        }
    }

    width: cardWidth
    implicitWidth: cardWidth
    implicitHeight: isPetiteOsd
                    ? petiteHeight
                    : (afterActionsY
                       + (hasInlineReply ? 10 + replyHeight : 0)
                       + pad + borderPx)
    height: implicitHeight
    clip: true

    color: Theme.cardBg
    radius: Theme.notifRadius
    border.width: 0
    border.color: "transparent"

    // Smooth entrance, swipe drag opacity falloff, and slide-right exit animation.
    opacity: card.exiting
        ? 0.0
        : (card.entered ? Math.max(0.25, 1.0 - (card._dragX / Math.max(1, card.width * 0.85))) : 0.0)
    Behavior on opacity {
        enabled: !card._dragging
        NumberAnimation { duration: Theme.durationFast; easing.type: Theme.easingDecelerate }
    }
    Behavior on _dragX {
        enabled: !card._dragging
        NumberAnimation { duration: Theme.durationFast; easing.type: Theme.easingDecelerate }
    }
    transform: Translate {
        x: card.exiting ? Math.max(card._dragX, 44) : card._dragX
        y: card.entered ? 0 : 10
        Behavior on x {
            enabled: !card._dragging
            NumberAnimation { duration: Theme.durationFast; easing.type: Theme.easingDecelerate }
        }
        Behavior on y { NumberAnimation { duration: Theme.durationNormal; easing.type: Theme.easingDecelerate } }
    }

    Component.onCompleted: {
        Qt.callLater(() => card.entered = true);
        card.startExpiryCountdown(card.timeout);
    }

    // Repeated notification with the same sync key updates this card in place.
    onRevChanged: {
        if (!card.exiting) card.startExpiryCountdown(card.timeout);
    }

    Timer {
        id: expiry
        repeat: false
        onTriggered: card.beginExit("expired")
    }

    Timer {
        id: exitTimer
        interval: 130
        repeat: false
        onTriggered: {
            if (card._exitReason === "expired") card.expired();
            else card.dismissed();
        }
    }

    HoverHandler { id: hover }

    // Swipe right anywhere on the card to dismiss.
    DragHandler {
        id: swipeDrag
        target: null
        enabled: !card.exiting && !replyInput.inputFocus
        yAxis.enabled: false
        xAxis.minimum: 0
        xAxis.maximum: card.width
        onActiveChanged: {
            if (active) {
                card._dragging = true;
            } else {
                const dragged = card._dragX;
                card._dragging = false;
                if (dragged >= 84) card.beginExit("dismissed");
                else card._dragX = 0;
            }
        }
        onTranslationChanged: {
            if (active) card._dragX = Math.max(0, translation.x);
        }
    }

    // Click: run default action / focus app. Right click: dismiss with slide-out.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: bodyText.hoveredLink.length > 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: (mouse) => {
            if (card.exiting || card._dragX > 6) return;
            if (mouse.button === Qt.RightButton) card.beginExit("dismissed");
            else card.activated();
        }
    }

    // ------------------------------------------------------------------ Petite OSD Layout
    NotificationCardOsd {
        visible: card.isPetiteOsd
        anchors.fill: parent
        hasValue: card.hasValue
        isMutedOsd: card.isMutedOsd
        hasIcon: card.hasIcon
        accentPx: card.accentPx
        borderPx: card.borderPx
        icon: card.icon
        glyph: card.glyph
        urgency: card.urgency
        value: card.value
        fontFamily: card.monoFontFamily
    }

    // ------------------------------------------------------------------ Standard Notification Layout
    Item {
        visible: !card.isPetiteOsd && card.hasIcon
        x: card.contentLeft
        y: card.contentTop + Math.round((card.rowMin - card.iconBox) / 2)
        width: card.iconBox
        height: card.iconBox

        AppIcon {
            id: cardIconImg
            visible: card.primaryIconSource.length > 0 && ready
            anchors.fill: parent
            size: card.iconBox
            source: card.primaryIconSource
            plateColor: card.urgency === 2 ? Theme.alpha(Theme.error, 0.14) : Theme.bg2
            plateBorderColor: "transparent"
        }

        Rectangle {
            visible: card.glyph.length > 0 && !cardIconImg.visible
            anchors.fill: parent
            radius: Theme.controlRadius
            color: card.urgency === 2 ? Theme.alpha(Theme.error, 0.14) : Theme.bg2
            border.width: 0

            BaseIcon {
                anchors.centerIn: parent
                icon: card.glyph
                size: Theme.sf(20)
                color: card.urgency === 2 ? Theme.error : Theme.fg1
            }
        }
    }

    Column {
        id: textCol
        visible: !card.isPetiteOsd
        x: card.textX
        y: card.contentTop + Math.round((card.rowHeight - height) / 2)
        width: card.width - card.borderPx - card.pad - card.textX
        spacing: Theme.spaceXXS

        // Meta row: uppercase source label + inline stack badge / status tag / hover actions
        Item {
            width: parent.width
            height: 18

            Text {
                anchors.left: parent.left
                anchors.right: metaRightRow.left
                anchors.rightMargin: Theme.spaceS
                anchors.verticalCenter: parent.verticalCenter
                text: card.appName.trim().length > 0 ? card.appName.trim().toUpperCase() : "NOTIFICATION"
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.family: card.fontFamily
                font.pixelSize: Theme.sf(9.5)
                font.bold: true
                font.letterSpacing: 0.6
                color: card.urgency === 2 ? Theme.error : Theme.fg3
            }

            Row {
                id: metaRightRow
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                // Inline sender stack count pill (never overlaps status tag or actions)
                Rectangle {
                    visible: card.stackCount > 1
                    anchors.verticalCenter: parent.verticalCenter
                    width: stackBadgeLbl.implicitWidth + 10
                    height: 16
                    radius: Theme.radiusSm
                    color: stackBadgeMouse.containsMouse ? Theme.bg1Hover : Theme.bg2
                    border.width: 0

                    Text {
                        id: stackBadgeLbl
                        anchors.centerIn: parent
                        text: card.stackExpanded ? "Collapse" : ("+" + (card.stackCount - 1))
                        font.family: card.monoFontFamily
                        font.pixelSize: Theme.sf(8.5)
                        font.bold: true
                        color: Theme.fg2
                    }

                    MouseArea {
                        id: stackBadgeMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: card.toggleStackRequested()
                    }
                }

                Text {
                    visible: !hover.hovered
                    anchors.verticalCenter: parent.verticalCenter
                    text: card.urgency === 2 ? "URGENT" : "now"
                    font.family: card.monoFontFamily
                    font.pixelSize: Theme.sf(8.5)
                    font.bold: card.urgency === 2
                    font.letterSpacing: card.urgency === 2 ? 0.5 : 0
                    color: card.urgency === 2 ? Theme.error : Theme.fg4
                }

                // Hover quick-actions: snooze app + dismiss card
                Rectangle {
                    visible: hover.hovered && card.appName.trim().length > 0 && !card.exiting
                    anchors.verticalCenter: parent.verticalCenter
                    width: 18
                    height: 18
                    radius: Theme.radiusSm
                    color: snoozeBtnMouse.containsMouse ? Theme.subtleBgHover : "transparent"

                    BaseIcon {
                        anchors.centerIn: parent
                        icon: "bell-off"
                        size: Theme.sf(11)
                        color: snoozeBtnMouse.containsMouse ? Theme.warning : Theme.fg3
                    }

                    MouseArea {
                        id: snoozeBtnMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: card.snoozeAppRequested(card.appName)
                    }
                }

                Rectangle {
                    visible: hover.hovered && !card.exiting
                    anchors.verticalCenter: parent.verticalCenter
                    width: 18
                    height: 18
                    radius: Theme.radiusSm
                    color: dismissBtnMouse.containsMouse ? Theme.alpha(Theme.error, 0.16) : "transparent"

                    BaseIcon {
                        anchors.centerIn: parent
                        icon: "x"
                        size: Theme.sf(11)
                        color: dismissBtnMouse.containsMouse ? Theme.error : Theme.fg3
                    }

                    MouseArea {
                        id: dismissBtnMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: card.beginExit("dismissed")
                    }
                }
            }
        }

        Text {
            width: parent.width
            text: card.summary
            visible: text.length > 0
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            elide: Text.ElideRight
            maximumLineCount: 2
            font.family: card.fontFamily
            font.pixelSize: card.fontPx
            font.weight: Font.DemiBold
            color: Theme.fg1
        }

        Text {
            id: bodyText
            width: parent.width
            text: card.formatSafeMarkup(card.body)
            visible: card.body.length > 0
            textFormat: Text.StyledText
            linkColor: Theme.compoundBrandFg
            wrapMode: Text.Wrap
            elide: Text.ElideRight
            maximumLineCount: 5
            lineHeight: 1.24
            font.family: card.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.fg2
            onLinkActivated: (url) => {
                if (/^https?:\/\//i.test(url)) Qt.openUrlExternally(url);
            }
        }
    }

    // Media / image thumbnail when notification supplies both an appIcon and an image.
    Rectangle {
        visible: card.hasMediaThumb
        x: card.contentLeft
        y: card.contentTop + card.rowHeight + 10
        width: card.width - card.borderPx - card.pad - card.contentLeft
        height: card.thumbHeight
        radius: Theme.cardRadius
        color: Theme.bg2
        border.width: 0
        clip: true

        Image {
            id: mediaThumbImg
            anchors.fill: parent
            source: card.mediaImageSource
            sourceSize: Qt.size(parent.width * 2, card.thumbHeight * 2)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: true
            smooth: true
        }
    }

    // Base UI Progress bar for non-petite cards with a progress value (e.g. battery countdowns).
    BaseProgressBar {
        visible: !card.isPetiteOsd && card.hasValue
        x: card.contentLeft
        y: card.afterThumbY + card.barGap
        width: card.width - card.borderPx - card.pad - card.contentLeft
        height: card.barHeight
        value: Math.max(0, Math.min(1, card.value / 100.0))
        accentColor: card.urgency === 2 ? Theme.error : Theme.compoundBrandBg
        trackHeight: card.barHeight
    }

    // Base UI Action buttons. Single action spans full width; two share width evenly.
    Flow {
        id: actionsFlow
        visible: !card.isPetiteOsd && card.hasActions
        x: card.contentLeft
        y: card.afterBarY + 10
        width: card.width - card.borderPx - card.pad - card.contentLeft
        spacing: Theme.spaceSNudge

        Repeater {
            model: card.actionList
            delegate: BaseButton {
                required property var modelData
                variant: "tonal"
                size: card.actionList.length === 1 ? "sm" : "xs"
                width: card.actionList.length === 1
                       ? actionsFlow.width
                       : (card.actionList.length === 2
                          ? Math.max(implicitWidth, Math.floor((actionsFlow.width - actionsFlow.spacing) / 2))
                          : implicitWidth)
                label: modelData.text
                onClicked: card.actionInvoked(modelData.id)
            }
        }
    }

    // Inline Reply bar (Notifications 2.0)
    Row {
        id: replyRow
        visible: !card.isPetiteOsd && card.hasInlineReply
        x: card.contentLeft
        y: card.afterActionsY + 10
        width: card.width - card.borderPx - card.pad - card.contentLeft
        height: card.replyHeight
        spacing: Theme.spaceSNudge

        BaseTextField {
            id: replyInput
            width: Math.max(60, parent.width - replySendBtn.width - parent.spacing)
            fieldHeight: parent.height
            placeholder: card.inlineReplyPlaceholder.length > 0 ? card.inlineReplyPlaceholder : "Reply…"
            onAccepted: card.submitReply()
            Keys.onEscapePressed: replyInput.inputItem.focus = false
        }

        BaseButton {
            id: replySendBtn
            readonly property bool canSend: replyInput.text.trim().length > 0
            width: 48
            variant: "primary"
            size: "xs"
            label: "Send"
            enabled: canSend
            onClicked: card.submitReply()
        }
    }
}
