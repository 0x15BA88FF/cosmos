import QtQuick
import QtQuick.Effects

import "../common"
import "../../config"
import "../../services"

// The card beside the aura: what has been heard, and the one click that puts
// it in the focused window.
//
// This is the only part of the overlay that takes input — the window's mask is
// this item's rectangle and nothing else (see DictationOverlay) — so the card
// has to be the whole click target. The body is one MouseArea that pastes; the
// two small buttons on the footer sit above it and take their own clicks
// first, which is how you get a second and third action out of a surface whose
// primary action is "click anywhere".
//
// It never takes the keyboard. The window asks for no focus at all, because
// the window the transcript is going *into* has to keep it — a card that stole
// focus to offer an Escape key would break the only thing it is for.
Item {
    id: card

    // 0 while idle, 1 while up. The overlay animates this; everything here
    // reads it.
    property real presence: 0

    readonly property color accent: Config.volumeColor

    // Fixed, so the card does not resize itself on every word. Wide enough for
    // about eight words a line, which is what makes the reveal read as speech
    // filling a space rather than as a line of text growing.
    readonly property int bodyWidth: 332
    readonly property int padding: 16

    implicitWidth: card.bodyWidth + card.padding * 2
    implicitHeight: layout.implicitHeight + card.padding * 2

    // The card grows as the transcript wraps to another line. Animated, or
    // each new line would be a jump — and the lines arrive mid-sentence, which
    // is exactly when the user is reading.
    Behavior on implicitHeight {
        NumberAnimation {
            duration: Config.durationSmooth
            easing.type: Config.easingStandard
        }
    }

    opacity: card.presence
    visible: card.presence > 0.001

    // Lifts and settles rather than only fading: a card that fades in at its
    // final position reads as a screenshot, one that travels a few pixels
    // reads as something arriving.
    transform: Translate { y: (1 - card.presence) * 10 }

    readonly property bool hovered: bodyHover.hovered

    // What the footer says, which is also the whole state model as the user
    // sees it: listening, waiting to be used, used.
    readonly property string headline: {
        if (DictationService.phase === DictationService.phaseSent)
            return "Pasted";
        if (DictationService.phase === DictationService.phaseReady)
            return DictationService.hasText ? "Transcribed" : "Nothing heard";
        return "Listening";
    }

    readonly property string hint: {
        if (DictationService.phase === DictationService.phaseSent)
            return "Into the focused window";
        if (!DictationService.hasText)
            return "Speak, or press the key again to stop";
        if (DictationService.phase === DictationService.phaseReady)
            return "Click to paste";
        return "Click to paste what you have so far";
    }

    // ---- the surface ------------------------------------------------------

    RectangularShadow {
        anchors.fill: surface
        radius: surface.radius
        color: Qt.rgba(0, 0, 0, 0.45)
        blur: card.hovered ? 36 : 26
        spread: 2
        offset: Qt.vector2d(0, 10)
        antialiasing: true
        z: -1

        Behavior on blur {
            NumberAnimation {
                duration: Config.durationQuick
                easing.type: Config.easingStandard
            }
        }
    }

    Rectangle {
        id: surface

        anchors.fill: parent
        radius: Config.cornerRadius
        antialiasing: true

        // Translucent rather than opaque: this sits over the window you are
        // dictating into, and seeing a little of it through the card is what
        // says "over" instead of "instead of".
        color: Qt.alpha(Config.card, card.hovered ? 0.94 : 0.88)
        border.width: 1
        border.color: Qt.alpha(card.accent, card.hovered ? 0.45 : 0.22)

        Behavior on color {
            ColorAnimation {
                duration: Config.durationQuick
                easing.type: Config.easingStandard
            }
        }
        Behavior on border.color {
            ColorAnimation {
                duration: Config.durationQuick
                easing.type: Config.easingStandard
            }
        }

        // A hairline of accent along the top edge, brightening with the level.
        // The card's own level readout, for the moments the user is looking at
        // the words rather than at the aura.
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: surface.radius
            anchors.rightMargin: surface.radius
            height: 1.5
            radius: 0.75
            color: Qt.alpha(card.accent, 0.3 + 0.6 * DictationService.level)
        }
    }

    // ---- the one click ----------------------------------------------------
    //
    // Over the surface and under the footer buttons. `acceptedButtons` is left
    // at the default — a right click on a card whose job is "click to paste"
    // should do the thing, not nothing.
    MouseArea {
        id: body

        anchors.fill: parent
        cursorShape: DictationService.hasText
            ? Qt.PointingHandCursor : Qt.ArrowCursor

        onClicked: {
            if (!DictationService.hasText)
                return;

            // A click while still listening means "that's enough, use it" —
            // stopping first so the unstable word is committed and the
            // transcript that gets pasted is the one that was on screen.
            if (DictationService.listening)
                DictationService.stop();

            DictationService.paste();
        }

        HoverHandler { id: bodyHover }
    }

    // ---- content ----------------------------------------------------------

    Column {
        id: layout

        anchors.fill: parent
        anchors.margins: card.padding
        spacing: 12

        // ---- header: badge, state, live strip -----------------------------
        Item {
            width: parent.width
            height: 30

            // The mic, in a disc that pulses with the level. Two rings: the
            // disc itself, and a halo outside it that only the level drives,
            // so the badge is a level meter as well as an icon.
            Rectangle {
                id: badge

                readonly property real pulse: DictationService.listening
                    ? DictationService.level : 0

                anchors.verticalCenter: parent.verticalCenter
                width: 30
                height: 30
                radius: 15
                antialiasing: true
                color: Qt.alpha(card.accent, 0.16 + 0.22 * pulse)

                Rectangle {
                    readonly property real r: 15 + 5 * badge.pulse

                    anchors.centerIn: parent
                    width: r * 2
                    height: r * 2
                    radius: r
                    antialiasing: true
                    color: "transparent"
                    border.width: 1
                    border.color: Qt.alpha(card.accent, 0.5 * badge.pulse)
                }

                Icon {
                    anchors.centerIn: parent
                    name: DictationService.phase === DictationService.phaseSent
                        ? "check" : "mic"
                    size: 15
                    color: DictationService.phase === DictationService.phaseSent
                        ? Config.successColor : card.accent
                }
            }

            Column {
                anchors.left: badge.right
                anchors.leftMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                Text {
                    text: card.headline
                    color: Config.foregroundColor
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }

                Text {
                    text: card.hint
                    color: Qt.alpha(Config.foregroundColor, 0.5)
                    font.pixelSize: 10
                }
            }

            // The same bands the aura draws, as a flat strip. Mirrors the ring
            // rather than showing anything new — on purpose: the aura is at the
            // cursor and the card is beside it, and the two reading the same is
            // what makes them one object rather than two.
            Row {
                id: strip

                readonly property int bars: 18

                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                visible: DictationService.listening

                Repeater {
                    model: strip.bars

                    Rectangle {
                        required property int index

                        // Spread over the low two thirds of the spectrum,
                        // where this demo's envelope actually puts energy
                        readonly property real value: DictationService.bars[
                            Math.floor(index * DictationService.barCount * 0.66
                                       / strip.bars)] || 0

                        anchors.verticalCenter: parent.verticalCenter
                        width: 2
                        height: Math.max(2, 2 + 18 * value)
                        radius: 1
                        antialiasing: true
                        color: Qt.alpha(card.accent, 0.3 + 0.6 * value)
                    }
                }
            }
        }

        // ---- the transcript ------------------------------------------------
        //
        // A Flow of one Text per word, not one Text of the whole string. The
        // reveal is the reason: each word fades up from the accent colour and
        // rises a couple of pixels as it lands, which cannot be done to part
        // of a single Text item. The partial hypothesis trails behind them,
        // dim, and is replaced by a committed word a beat later.
        Flow {
            id: flow

            width: parent.width
            spacing: 5

            // The *count*, not the array.
            //
            // `DictationService.words` is replaced wholesale on every commit —
            // it has to be, since mutating an array in place fires no change
            // signal — and a Repeater handed a new array resets its model:
            // every delegate is destroyed and rebuilt. So every word already on
            // the card restarted its entry animation each time another word
            // landed, four times a second. Measured as the committed text being
            // invisible in a frame grabbed just after a commit, and as the
            // whole line flickering in motion.
            //
            // Bound to the length, the Repeater only ever *appends* a delegate.
            // The words already shown are left alone and only the new one
            // animates, which is what the reveal was supposed to be.
            Repeater {
                model: DictationService.words.length

                Text {
                    id: word

                    required property int index

                    text: DictationService.words[word.index] || ""
                    font.pixelSize: 14
                    color: Config.foregroundColor

                    // Starting state of the entry animation below. Set as
                    // plain values, not bindings, so the animation can write
                    // over them without the binding fighting back.
                    opacity: 0

                    transform: Translate { id: lift; y: 5 }

                    ParallelAnimation {
                        id: entry

                        running: true

                        NumberAnimation {
                            target: word
                            property: "opacity"
                            to: 1
                            duration: Config.durationSmooth
                            easing.type: Config.easingStandard
                        }

                        NumberAnimation {
                            target: lift
                            property: "y"
                            to: 0
                            duration: Config.durationSmooth
                            easing.type: Config.easingStandard
                        }

                        // Lands lit and cools to the text colour. Short — the
                        // words arrive about four a second and a slow fade
                        // would leave half the sentence glowing.
                        ColorAnimation {
                            target: word
                            property: "color"
                            from: card.accent
                            to: Config.foregroundColor
                            duration: Config.durationStandard
                            easing.type: Config.easingStandard
                        }
                    }
                }
            }

            // The unstable word. Italic and half-lit, the convention every
            // dictation UI uses for "heard, not confirmed".
            Text {
                visible: DictationService.partial !== ""
                text: DictationService.partial
                font.pixelSize: 14
                font.italic: true
                color: Qt.alpha(card.accent, 0.72)
            }

            // Nothing yet. Takes the place of the first word so the card opens
            // at its full height instead of growing by a line immediately.
            Text {
                visible: !DictationService.hasText
                    && DictationService.partial === ""
                text: "…"
                font.pixelSize: 14
                color: Qt.alpha(Config.foregroundColor, 0.3)
            }
        }

        // ---- footer ----------------------------------------------------------
        Item {
            width: parent.width
            height: 22

            // Doubles as the buttons’ label. The island’s Tooltip cannot be used
            // here — it renders through TooltipService into the island window’s
            // own overlay layer, which this window is not — and a second tooltip
            // mechanism for two buttons is not worth owning. The line is already
            // on the card and already dim, so naming the hovered button in it
            // costs no chrome at all.
            //
            // Otherwise: a word count, not a progress bar. There is nothing to
            // be a fraction of, and it is the one number that says the session
            // is still going while the words are between bursts.
            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter

                text: {
                    if (copyButton.hovered)
                        return "Copy to the clipboard instead";
                    if (discardButton.hovered)
                        return "Discard the transcript";
                    return DictationService.words.length === 1
                        ? "1 word"
                        : DictationService.words.length + " words";
                }

                color: Qt.alpha(Config.foregroundColor,
                                copyButton.hovered || discardButton.hovered ? 0.7 : 0.4)
                font.pixelSize: 10
            }

            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                // Over the body MouseArea because they are declared after it,
                // and a MouseArea accepts its press by default — so a click on
                // one of these does not also reach the paste underneath.
                IconButton {
                    id: copyButton

                    icon: "copy"
                    iconSize: 13
                    implicitWidth: 22
                    implicitHeight: 22
                    buttonColor: Qt.alpha(Config.foregroundColor, 0.08)
                    hoverColor: Qt.alpha(card.accent, 0.3)
                    interactive: DictationService.hasText
                    opacity: DictationService.hasText ? 1 : 0.35

                    onClicked: DictationService.copy()
                }

                IconButton {
                    id: discardButton

                    icon: "x"
                    iconSize: 13
                    implicitWidth: 22
                    implicitHeight: 22
                    buttonColor: Qt.alpha(Config.foregroundColor, 0.08)
                    hoverColor: Qt.alpha(Config.dangerColor, 0.45)

                    onClicked: DictationService.dismiss()
                }
            }
        }
    }
}
