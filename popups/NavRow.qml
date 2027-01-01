import QtQuick
import QtQuick.Layouts
import ".."

// Base UI drill-in navigation row for popup hub views (Launcher, Appearance, Bar & Shell).
BaseListItem {
    id: nav

    property alias glyph: nav.leadingIcon
    property alias title: nav.headline
    property alias subtitle: nav.supportingText
    property string badge: ""
    property string shortcut: ""
    property bool shortcutActive: false

    Shortcut {
        sequence: nav.shortcut
        enabled: nav.shortcut.length > 0 && nav.shortcutActive && nav.visible && nav.enabled
        onActivated: nav.clicked()
    }

    interactive: true
    leadingIconBadge: true
    padX: Theme.spaceS
    padY: Theme.spaceXS
    radius: Theme.controlRadius

    BaseBadge {
        visible: nav.badge.length > 0
        text: nav.badge
        appearance: "tint"
        tone: "neutral"
        compact: true
    }

    BaseBadge {
        visible: nav.shortcut.length > 0
        text: nav.shortcut.toUpperCase()
        appearance: nav.hovered ? "tint" : "outline"
        tone: nav.hovered ? "brand" : "neutral"
        compact: true
    }

    BaseIcon {
        icon: "chevron-right"
        size: Theme.sf(15)
        color: nav.hovered ? Theme.compoundBrandFg : Theme.fg3
    }
}
