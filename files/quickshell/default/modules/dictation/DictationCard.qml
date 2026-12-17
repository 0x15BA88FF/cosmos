import QtQuick
import QtQuick.Effects

import "../../config"
import "../../services"

// The card beside the aura: the words, and nothing else.
//
// It carried a mic badge that pulsed, a state line ("Listening",
// "Transcribed") and a word count. All gone. The glow at the cursor already
// says a session is running, and it says it where the user is looking;
// repeating that here in three more places turned a surface whose only job is
// *the text you just said* into a status readout with the text underneath.
//
// Left click types it into the focused window, right click copies it. Nothing
// on the card says so — there is nowhere left to say it, and it is a thing you
// learn once.
Item {
    id: card

    // 0 while idle, 1 while up. The overlay animates this; everything here
    // reads it.
    property real presence: 0

    readonly property color accent: Config.volumeColor

    // The session is over and this is the confirmation frame
    readonly property bool done: DictationService.finished

    // Fixed, so the card never resizes sideways as words arrive
    readonly property int bodyWidth: 332
    readonly property int padding: 16

    implicitWidth: card.bodyWidth + card.padding * 2

    // Deliberately *not* animated.
    //
    // There was a `Behavior` here, and it is what made the whole card appear
    // to animate every time a word landed: a word that wrapped the text onto
    // another line grew the card, and the growth was a 200ms ease that moved
    // every line already on it. Growth is instant now, and the only thing that
    // animates is the word that just arrived.
    implicitHeight: Math.max(flow.implicitHeight, 18) + card.padding * 2

    opacity: card.presence
    visible: card.presence > 0.001

    // Lifts and settles as it opens rather than only fading
    transform: Translate { y: (1 - card.presence) * 10 }

    readonly property bool hovered: bodyHover.hovered
    readonly property int clickCount: body.clicks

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

        // The only confirmation left now that no text says "Typed" or
        // "Copied": the outline goes green for the moment the card is still up
        // after an action. Colour where a word used to be.
        border.color: card.done
            ? Qt.alpha(Config.successColor, 0.9)
            : Qt.alpha(card.accent, card.hovered ? 0.45 : 0.22)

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
    }

    // ---- the two clicks -----------------------------------------------------
    MouseArea {
        id: body

        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: DictationService.hasText
            ? Qt.PointingHandCursor : Qt.ArrowCursor

        // Counted for `dictationDebug` whatever the click then does, so "is
        // this surface receiving pointer events?" stays answerable separately
        // from "did the paste work?"
        property int clicks: 0

        onClicked: mouse => {
            body.clicks++;

            if (!DictationService.hasText)
                return;

            // A click while still listening means "that's enough, use it" —
            // stop first, so what gets used is the transcript on screen.
            if (DictationService.listening)
                DictationService.stop();

            if (mouse.button === Qt.RightButton)
                DictationService.copy();
            else
                DictationService.paste();
        }

        HoverHandler { id: bodyHover }
    }

    // ---- the transcript ------------------------------------------------
    //
    // A Flow of one Text per word, not one Text of the whole string, so each
    // word can fade in as it lands.
    //
    // The Repeater is bound to the *count*, never to the array.
    // `DictationService.words` is replaced wholesale on every commit — an
    // array mutated in place fires no change signal — and a Repeater handed a
    // new array resets its model: every delegate destroyed and rebuilt, so
    // every word on the card re-animates each time another one arrives. Bound
    // to the length it only ever appends, and the words already shown are left
    // untouched.
    Flow {
        id: flow

        x: card.padding
        y: card.padding
        width: card.bodyWidth
        spacing: 5

        Repeater {
            model: DictationService.words.length

            Text {
                id: word

                required property int index

                text: DictationService.words[word.index] || ""
                font.pixelSize: 14
                color: Config.foregroundColor

                // Starting state for the entry animation below. Plain values,
                // not bindings, so the animation can write over them.
                opacity: 0

                transform: Translate { id: lift; y: 4 }

                // Runs once, on creation, for the word that was just added.
                // Nothing already on the card moves.
                ParallelAnimation {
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
                }
            }
        }

        // What whisper has heard but not settled on. Italic and half-lit, the
        // convention every dictation UI uses for an unstable hypothesis.
        Text {
            visible: DictationService.partial !== ""
            text: DictationService.partial
            font.pixelSize: 14
            font.italic: true
            color: Qt.alpha(card.accent, 0.72)
        }

        // Nothing heard yet, so the card opens at a sensible size rather than
        // as a bare rounded sliver
        Text {
            visible: !DictationService.hasText
                && DictationService.partial === ""
                && DictationService.notice === ""
            text: "…"
            font.pixelSize: 14
            color: Qt.alpha(Config.foregroundColor, 0.3)
        }

        // Something went wrong, in words, in the place the words go. The card
        // has nowhere else to put it and a session that fails in silence is
        // worse than one that takes a line to explain itself.
        Text {
            width: flow.width
            visible: DictationService.notice !== ""
            text: DictationService.notice
            font.pixelSize: 13
            wrapMode: Text.WordWrap
            color: Config.dangerColor
        }
    }
}
