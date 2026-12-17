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

    // The session is over and the card is showing its confirmation
    readonly property bool done: DictationService.finished

    // Clicks this card has received, for `dictationDebug`. Counted whatever
    // the click goes on to do, so "did a pointer event arrive?" can be
    // answered separately from "did the paste work?".
    readonly property int clickCount: body.clicks

    // The whole state model as the user sees it: listening, waiting to be
    // used, used — and which way it was used.
    readonly property string headline: {
        if (DictationService.phase === DictationService.phaseSent)
            return "Typed";
        if (DictationService.phase === DictationService.phaseCopied)
            return "Copied";
        if (DictationService.phase === DictationService.phaseReady)
            return DictationService.hasText ? "Transcribed" : "Nothing heard";
        return "Listening";
    }

    readonly property string hint: {
        if (DictationService.phase === DictationService.phaseSent)
            return "Into the focused window";
        if (DictationService.phase === DictationService.phaseCopied)
            return "On the clipboard";
        if (!DictationService.hasText)
            return "Speak, or press the key again to stop";
        return "Click to type it, right click to copy";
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

        // A hairline of accent along the top edge. Static: it used to
        // brighten with the level, which made it one more waveform on a card
        // that should not have one.
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: surface.radius
            anchors.rightMargin: surface.radius
            height: 1.5
            radius: 0.75
            color: Qt.alpha(card.accent, 0.45)
        }
    }

    // ---- the two clicks -----------------------------------------------------
    //
    // Left types the transcript into the focused window, right puts it on the
    // clipboard. The whole card is the target for both: it is the only part of
    // this window that takes input at all (the mask), and splitting a surface
    // that small into buttons gave targets too fiddly to hit.
    MouseArea {
        id: body

        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: DictationService.hasText
            ? Qt.PointingHandCursor : Qt.ArrowCursor

        // Counted for `dictationDebug`, whatever the click then does. The
        // question "is this surface receiving pointer events at all?" has to
        // be answerable without a working paste behind it — it is the first
        // fork in diagnosing a card that does nothing when clicked.
        property int clicks: 0

        onClicked: mouse => {
            body.clicks++;

            if (!DictationService.hasText)
                return;

            // A click while still listening means "that's enough, use it" —
            // stopping first so the unstable word is committed and what gets
            // used is the transcript that was on screen.
            if (DictationService.listening)
                DictationService.stop();

            if (mouse.button === Qt.RightButton)
                DictationService.copy();
            else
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

        // ---- header: badge and state --------------------------------------
        //
        // No level meter here, and no spectrum. The audio is drawn once, at
        // the cursor, where the user is already looking — a second copy of it
        // on the card was the same information twice and made a surface whose
        // job is *words* look like a surface whose job is sound.
        Item {
            width: parent.width
            height: 30

            // The mic. Breathes on its own clock rather than on the level:
            // a disc that tracked the level was a waveform by another name,
            // and this only has to say "live".
            Rectangle {
                id: badge

                property real pulse: 0

                SequentialAnimation on pulse {
                    running: DictationService.listening
                    loops: Animation.Infinite
                    NumberAnimation {
                        to: 1
                        duration: Config.durationPulse
                        easing.type: Config.easingPulse
                    }
                    NumberAnimation {
                        to: 0
                        duration: Config.durationPulse
                        easing.type: Config.easingPulse
                    }
                }

                anchors.verticalCenter: parent.verticalCenter
                width: 30
                height: 30
                radius: 15
                antialiasing: true
                color: Qt.alpha(card.done ? Config.successColor : card.accent,
                                0.16 + 0.14 * badge.pulse)

                Rectangle {
                    readonly property real r: 15 + 4 * badge.pulse

                    anchors.centerIn: parent
                    width: r * 2
                    height: r * 2
                    radius: r
                    antialiasing: true
                    color: "transparent"
                    border.width: 1
                    border.color: Qt.alpha(card.accent, 0.4 * badge.pulse)
                }

                Icon {
                    anchors.centerIn: parent
                    name: card.done ? "check" : "mic"
                    size: 15
                    color: card.done ? Config.successColor : card.accent
                }
            }

            Column {
                anchors.left: badge.right
                anchors.leftMargin: 10
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                Text {
                    width: parent.width
                    text: card.headline
                    color: Config.foregroundColor
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                Text {
                    width: parent.width
                    text: card.hint
                    color: Qt.alpha(Config.foregroundColor, 0.5)
                    font.pixelSize: 10
                    elide: Text.ElideRight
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
        //
        // No buttons. There were two — copy and discard — and they were 22px
        // targets on a surface the user could not reliably hit at all; a
        // control you cannot press is worse than no control, because it still
        // asks to be tried. Both actions moved onto the clicks the card
        // already takes, and this line is where they are written down.
        Item {
            width: parent.width
            height: 16

            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: DictationService.words.length === 1
                    ? "1 word"
                    : DictationService.words.length + " words"
                color: Qt.alpha(Config.foregroundColor, 0.4)
                font.pixelSize: 10
            }

            Text {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                visible: DictationService.hasText && !card.done
                text: "click types · right click copies"
                color: Qt.alpha(Config.foregroundColor, 0.4)
                font.pixelSize: 10
            }
        }
    }
}
