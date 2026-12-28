import QtQuick
import ".."
import "NotificationCardMarkup.js" as Markup

// One notification card:
// - Ordinary notifications use the SwayNC-inspired stacked layout.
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
    property string appName: ""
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

    readonly property int cardWidth: isPetiteOsd ? 264 : (hasInlineReply ? 336 : 324)
    readonly property int petiteHeight: 50
    readonly property int borderPx: 1
    readonly property int accentPx: 0
    readonly property int pad: 14
    readonly property int iconBox: 38
    readonly property int rowMin: 44
    readonly property int barGap: 10
    readonly property int barHeight: 6
    readonly property int replyHeight: 30

    // low = muted, normal = accent, critical = error
    readonly property color accent: isMutedOsd ? Theme.outline
                                  : urgency === 2 ? Theme.error
                                  : urgency === 0 ? Theme.color8
                                  : Theme.primary

    readonly property int contentTop: borderPx + pad
    readonly property int textX: hasIcon ? (pad + iconBox + 12) : pad
    readonly property int rowHeight: Math.max(hasIcon ? rowMin : 0, textCol.implicitHeight)
    readonly property int thumbHeight: 112
    readonly property int afterThumbY: contentTop + rowHeight + (hasMediaThumb ? 10 + thumbHeight : 0)
    readonly property int afterBarY: afterThumbY + (hasValue ? barGap + barHeight : 0)
    readonly property int afterActionsY: afterBarY + (hasActions ? 10 + Math.max(28, actionsFlow.implicitHeight) : 0)

    function _escapeTextSegment(seg) { return Markup.escapeTextSegment(seg); }
    function formatSafeMarkup(raw) { return Markup.formatSafeMarkup(raw); }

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

    color: Theme.alpha(Theme.surface, 0.97)
    radius: Theme.notifRadius
    border.width: Theme.popupBorderWidth
    border.color: card.urgency === 2
        ? Theme.alpha(Theme.error, 0.85)
        : (hover.hovered ? Theme.alpha(Theme.primary, 0.55) : Theme.popupBorderColor)
    Behavior on border.color { ColorAnimation { duration: 120 } }

    // Smooth M3 Expressive entrance animation without shifting Column layout geometry.
    property bool entered: false
    opacity: entered ? 1.0 : 0.0
    Behavior on opacity { NumberAnimation { duration: Theme.motionDefaultEffectsDuration; easing.type: Easing.OutCubic } }
    transform: Translate {
        y: card.entered ? 0 : 10
        Behavior on y { NumberAnimation { duration: Theme.motionDefaultSpatialDuration; easing.type: Theme.motionSpatialEasing; easing.overshoot: Theme.motionDefaultOvershoot * 0.5 } }
    }
    Component.onCompleted: {
        Qt.callLater(() => card.entered = true);
        if (!card.isPetiteOsd && card.timeout > 0) {
            expiryBarAnim.restart();
        }
    }

    // A repeated notification with the same sync key updates this card in place;
    // start the countdown again.
    onRevChanged: {
        if (!hover.hovered && !replyInput.activeFocus) expiry.restart();
        if (!card.isPetiteOsd && card.timeout > 0) {
            expiryBarAnim.restart();
        }
    }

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
        fontFamily: card.fontFamily
    }

    // ------------------------------------------------------------------ Standard Notification Layout
    Item {
        visible: !card.isPetiteOsd && card.hasIcon
        x: card.borderPx + card.pad
        y: card.contentTop + Math.round((card.rowMin - card.iconBox) / 2)
        width: card.iconBox
        height: card.iconBox

        AppIcon {
            id: cardIconImg
            visible: card.primaryIconSource.length > 0 && ready
            anchors.fill: parent
            size: card.iconBox
            source: card.primaryIconSource
            plateColor: card.urgency === 2 ? Theme.alpha(Theme.error, 0.14) : Theme.surfaceContainerHigh
            plateBorderColor: card.urgency === 2 ? Theme.alpha(Theme.error, 0.55) : Theme.outline_variant
        }

        Rectangle {
            visible: card.glyph.length > 0 && !cardIconImg.visible
            anchors.fill: parent
            radius: Theme.controlRadius
            color: card.urgency === 2 ? Theme.alpha(Theme.error, 0.14) : Theme.surfaceContainerHigh
            border.width: 1
            border.color: card.urgency === 2 ? Theme.alpha(Theme.error, 0.55) : Theme.outline_variant

            Text {
                anchors.centerIn: parent
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: Theme.icon(card.glyph)
                font.family: Theme.iconFontFor(card.glyph)
                font.pixelSize: Theme.iconPx(card.glyph, Theme.sf(20))
                color: card.urgency === 2 ? Theme.error : Theme.foreground
            }
        }
    }

    Column {
        id: textCol
        visible: !card.isPetiteOsd
        x: card.borderPx + card.textX
        y: card.contentTop + Math.round((card.rowHeight - height) / 2)
        width: card.width - card.borderPx * 2 - card.pad - card.textX
        spacing: 3

        // Meta row: uppercase source label + status indicator
        Item {
            width: parent.width
            height: 13

            Text {
                anchors.left: parent.left
                anchors.right: statusTag.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: card.appName.trim().length > 0 ? card.appName.trim().toUpperCase() : "NOTIFICATION"
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.family: card.fontFamily
                font.pixelSize: Theme.sf(9)
                font.bold: true
                font.letterSpacing: 0.6
                color: card.urgency === 2 ? Theme.error : Theme.on_surface_variant
            }

            Text {
                id: statusTag
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: card.urgency === 2 ? "URGENT" : "now"
                font.family: card.fontFamily
                font.pixelSize: Theme.sf(8)
                font.bold: card.urgency === 2
                font.letterSpacing: card.urgency === 2 ? 0.5 : 0
                color: card.urgency === 2 ? Theme.error : Theme.outline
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
            font.bold: true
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
            maximumLineCount: 5
            lineHeight: 1.22
            font.family: card.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.alpha(Theme.foreground, 0.80)
            onLinkActivated: (url) => {
                if (/^https?:\/\//i.test(url)) Qt.openUrlExternally(url);
            }
        }
    }

    // Media / image thumbnail when notification supplies both an appIcon and an image.
    Rectangle {
        visible: card.hasMediaThumb
        x: card.borderPx + card.pad
        y: card.contentTop + card.rowHeight + 10
        width: card.width - card.borderPx * 2 - card.pad * 2
        height: card.thumbHeight
        radius: Theme.notifRadius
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

    // M3 Expressive Progress bar for non-petite cards with a progress value (e.g. battery countdowns).
    M3ProgressBar {
        visible: !card.isPetiteOsd && card.hasValue
        x: card.borderPx + card.pad
        y: card.afterThumbY + card.barGap
        width: card.width - card.borderPx * 2 - card.pad * 2
        height: card.barHeight
        value: Math.max(0, Math.min(1, card.value / 100.0))
        accentColor: card.urgency === 2 ? Theme.error : Theme.primary
        trackHeight: card.barHeight
    }

    // M3 Expressive Action buttons. Single action spans full width; two share width evenly.
    Flow {
        id: actionsFlow
        visible: !card.isPetiteOsd && card.hasActions
        x: card.borderPx + card.pad
        y: card.afterBarY + 10
        width: card.width - card.borderPx * 2 - card.pad * 2
        spacing: 6

        Repeater {
            model: card.actionList
            delegate: M3Button {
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
        x: card.borderPx + card.pad
        y: card.afterActionsY + 10
        width: card.width - card.borderPx * 2 - card.pad * 2
        height: card.replyHeight
        spacing: 6

        Rectangle {
            width: Math.max(60, parent.width - replySendBtn.width - parent.spacing)
            height: parent.height
            radius: Theme.notifRadius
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
            radius: Theme.notifRadius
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

    // Subtle 2px bottom expiry countdown bar (pauses while hovered or replying).
    // No close button: right-click anywhere on the card to dismiss.
    Rectangle {
        id: expiryBar
        visible: !card.isPetiteOsd && card.timeout > 0
        x: card.borderPx
        y: card.height - card.borderPx - height
        height: 2
        width: Math.max(0, card.width - card.borderPx * 2)
        color: Theme.alpha(card.accent, 0.55)

        NumberAnimation {
            id: expiryBarAnim
            target: expiryBar
            property: "width"
            from: Math.max(0, card.width - card.borderPx * 2)
            to: 0
            duration: Math.max(100, card.timeout)
            paused: hover.hovered || replyInput.activeFocus
        }
    }
}
