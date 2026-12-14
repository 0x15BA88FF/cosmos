import QtQuick
import QtQuick.Effects

import "../../config"
import "../../services"

// The shell every alert card lives in: pill background, shadow, open/close
// animation, lifespan and gestures. What the card *says* is not the shell's
// business — each alert provides its own view, which the shell hosts and
// sizes around, the way the island's pill hosts its views
Item {
    id: card

    // Roles carried by AlertService.model, declared as required properties
    // so they are real, change-notifying properties of the card — the stack
    // layout reads them from sibling cards via repeater.itemAt, which only
    // works for real properties
    required property string key
    required property var view
    required property int timeout
    required property int revision
    required property bool closing

    readonly property real radius: Math.min(Config.cornerRadius, card.height / 2)

    // The card starts collapsed and grows in like the island's pill
    property bool entered: false

    // Horizontal displacement while being swiped; also carries the card
    // out of the screen on a fling dismissal
    property real offset: 0

    // Set while the card is flying out after a fling; it rides the same
    // fade as the closing animation and is removed once it is done
    property bool flying: false

    // One inset on both axes, so the gap above the content reads as the same
    // gap as the one beside it. Cut from 10 to suit AlertIcon's 24px disc,
    // which replaced a bare 16px glyph: at 10 a one-line card came out 44
    // tall against a 36px pill and every alert looked inflated. At 6 the
    // arithmetic lands exactly — 24 + 6 * 2 is pillHeight — so a one-line
    // card is the island's pill rather than merely close to it, which is
    // what pillHeight's floor was always describing.
    //
    // This is also what the disc buys horizontally: it carries its own
    // breathing room around the glyph, so the left edge needs less inset
    // than a bare glyph did, and the glyph's optical centre stays put.
    readonly property int pad: 6
    // Alert cards own their shared width; heights remain content-driven.
    // The width is the control centre's (Config.cardWidth), which the
    // notification toasts also take, so a card under the pill lines up with
    // the panel it hangs beneath instead of being a narrower pill below a
    // wider one.
    readonly property int cardWidth: Config.cardWidth

    // A simple one-liner card is an island-pill-sized pill
    readonly property int pillHeight: 36

    // Every alert shares one width, so no card ends up a different size
    // than its neighbour. Only the height varies per content so far; wider
    // content (notifications with more lines, later) adds height, never
    // width
    readonly property int contentWidth: card.cardWidth - card.pad * 2

    implicitWidth: card.cardWidth
    implicitHeight: Math.max(card.pillHeight, viewLoader.implicitHeight + card.pad * 2)

    width: card.implicitWidth
    height: card.entered && !card.closing ? card.implicitHeight : 0
    opacity: card.closing || card.flying ? 0 : 1

    transform: Translate { x: card.offset }

    // Open and close share the island's duration and easing so the whole
    // stack moves as one system
    Behavior on height {
        NumberAnimation { duration: Config.animationDuration; easing.type: Config.easingStandard }
    }

    Behavior on opacity {
        NumberAnimation { duration: Config.animationDuration; easing.type: Config.easingStandard }
    }

    // A released swipe snaps back or flies out with the island's duration
    // and easing; while the finger is down the card follows it raw
    Behavior on offset {
        enabled: !swipe.active

        NumberAnimation { duration: Config.animationDuration; easing.type: Config.easingStandard }
    }

    Component.onCompleted: {
        card.entered = true;
        expiry.restart();
    }

    // Hovering a card holds its lifespan like a peek: the countdown stops
    // while the cursor is over it and restarts when it leaves
    HoverHandler {
        onHoveredChanged: hovered ? expiry.stop() : expiry.restart()
    }

    // Clicking a card dismisses it
    TapHandler {
        onTapped: AlertService.beginClose(key)
    }

    // Right-clicking a card dismisses it too, riding the usual closing
    // animation (collapse back into a sliver and fade)
    TapHandler {
        acceptedButtons: Qt.RightButton

        onTapped: AlertService.beginClose(key)
    }

    // Swiping a card sideways drags it along; past the distance or speed
    // threshold it flies out in the swipe's direction and is removed
    DragHandler {
        id: swipe

        target: null
        acceptedButtons: Qt.LeftButton
        xAxis.enabled: true
        yAxis.enabled: false
        enabled: !card.closing && !card.flying

        onTranslationChanged: card.offset = translation.x

        onActiveChanged: {
            if (active)
                return;

            const flung = Math.abs(card.offset) > card.width / 3
                || Math.abs(centroid.velocity.x) > 600;

            if (flung)
                card.flyOut(card.offset > 0 ? 1 : -1);
            else
                card.offset = 0; // snaps back through the Behavior
        }
    }

    // Rides the same fade as the closing animation while sliding out
    function flyOut(direction) {
        if (card.closing || card.flying)
            return;

        card.flying = true;
        expiry.stop();
        card.offset = direction * (card.width + 60);
    }

    // A refreshed card (same key pushed again) gets a fresh lifespan, and a
    // card that stops closing (revived) gets one too
    onRevisionChanged: expiry.restart()
    onClosingChanged: if (!closing) expiry.restart()

    Timer {
        id: expiry

        interval: timeout
        onTriggered: AlertService.beginClose(key)
    }

    // Removes the card once its close or fling animation has run its
    // course. Guarded: a card revived (pushed again) while this timer was
    // already counting down is no longer closing and must survive
    Timer {
        id: removeTimer

        running: card.closing || card.flying
        interval: Config.animationDuration + 20
        onTriggered: if (card.closing || card.flying) AlertService.remove(key)
    }

    // Drop shadow behind the card; mirrors its shape and radius so the
    // shadow follows the card as it opens and closes
    RectangularShadow {
        anchors.fill: parent
        radius: card.radius

        color: Qt.rgba(0, 0, 0, 0.35)
        blur: 14
        spread: 2
        offset: Qt.vector2d(0, 8)
        antialiasing: true
    }

    Rectangle {
        id: body

        anchors.fill: parent
        // Clamped to height/2 so the card is a perfect circle while it
        // opens and closes, like the island's pill
        radius: card.radius
        color: Config.backgroundColor
        clip: true

        Loader {
            id: viewLoader

            sourceComponent: card.view

            // The card owns the width now, so the content stretches across
            // the card's inner area instead of hugging its own implicit width
            width: card.contentWidth
            x: (card.width - card.contentWidth) / 2
            y: (card.height - card.implicitHeight + card.pad * 2) / 2

            Binding {
                target: viewLoader.item
                property: "width"
                value: viewLoader.width
                when: viewLoader.item !== null
            }
        }
    }
}
