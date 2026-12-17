import QtQuick

import "../../config"
import "../../services"

// The glow at the cursor while dictation is listening. Centred on its own
// parent, so the overlay moves *this* and the aura's internals never deal in
// screen coordinates.
//
// Five things, drawn outwards:
//
//   shade    a dark disc under everything, so the glow has something to glow
//            against whatever the cursor happens to be sitting on.
//   bloom    stacked translucent circles, brightest at the middle. A blurred
//            circle would be one item instead of ten, but MultiEffect's blur
//            is a shader pass over a 440px box every frame for a result these
//            rings already give — and the rings cost nothing and look the same
//            at every scale.
//   wave     a ring of bars, one per band of DictationService.bars, mirrored
//            left to right so the spectrum sweeps down one side and back up
//            the other. Symmetry is what makes it read as a voice and not as a
//            loading spinner.
//   ripples  rings that expand and fade on a loop, three of them out of phase.
//            Not peak-triggered: a peak detector over a synthesised envelope
//            fires on nothing in particular, and a steady breath under a
//            level-driven opacity already follows the speech.
//   spark    one dot orbiting the ring, because a shape that only pulses looks
//            paused between words and a shape that also travels never does.
//
// Nothing in here accepts input. The overlay's mask excludes all of it, so the
// aura can sit over a button and the button is still clickable — which is the
// requirement this whole surface is built around.
Item {
    id: aura

    // 0 while idle, 1 while up. Everything fades and scales off this, so the
    // overlay only has to animate one number to open and close the aura.
    property real presence: 0

    // Loudness, 0..1
    property real level: 0

    // Whether a session is actually listening, as opposed to finished and
    // waiting to be clicked. The figure keeps its shape either way but drops
    // most of its weight: at rest the shade and the bloom are what is left,
    // and left at full strength they are a grey smudge under the card rather
    // than a mark at the cursor.
    property bool live: true

    // Not readonly: a Behavior animates the property, and Qt refuses to
    // install one on a property it cannot write
    property real weight: aura.live ? 1 : 0.4

    Behavior on weight {
        NumberAnimation {
            duration: Config.durationReveal
            easing.type: Config.easingStandard
        }
    }

    // Radius the wave's bars start at, which is also what the bloom is sized
    // against. Grows a little with the level so the whole figure breathes
    // rather than only its middle.
    readonly property real waveRadius: (58 + 16 * aura.level)
        * (0.6 + 0.4 * aura.presence)

    readonly property color accent: Config.volumeColor

    // Big enough for the outermost ripple at full stretch. The item is
    // centred on the cursor by its parent, so this is the whole footprint.
    readonly property int span: 440

    implicitWidth: aura.span
    implicitHeight: aura.span

    opacity: aura.presence
    visible: aura.presence > 0.001

    // ---- shade ----------------------------------------------------------
    //
    // A dark disc under everything else, fading out well before the ripples
    // reach their limit.
    //
    // This is what makes the aura work on an arbitrary background. The first
    // version had only the violet bloom, and over a dark wallpaper it was
    // handsome and over a light one it was gone — measured against a pale
    // impressionist wallpaper, where a 12%-alpha violet over pink is nothing
    // at all. A glow needs something to glow *against*, and at the cursor
    // there is no telling what is underneath, so the aura brings its own.
    //
    // Weak enough to disappear against a dark desktop, where it is not needed.
    Repeater {
        model: 9

        Rectangle {
            required property int index

            readonly property real step: index / 8
            readonly property real r: aura.waveRadius * (0.5 + step * 1.6)

            anchors.centerIn: parent
            width: r * 2
            height: r * 2
            radius: r
            antialiasing: true

            color: Qt.rgba(0, 0, 0, 0.2 * Math.pow(1 - step, 1.7) * aura.weight)
        }
    }

    // ---- bloom ---------------------------------------------------------
    //
    // Ten circles, each larger and fainter than the last. The alpha falls
    // off faster than the radius grows (hence the power), which is what makes
    // the edge read as soft rather than as seven visible rings.
    Repeater {
        model: 10

        Rectangle {
            required property int index

            readonly property real step: index / 9

            // Innermost sits just inside the wave ring; outermost reaches
            // about two and a half times that
            readonly property real r: aura.waveRadius
                * (0.32 + step * 1.55)
                * (0.78 + 0.22 * aura.level)

            anchors.centerIn: parent
            width: r * 2
            height: r * 2
            radius: r
            antialiasing: true

            // The level term has a floor rather than scaling from zero: the
            // gap between two words is silence, and an aura that went out in
            // every gap would strobe rather than breathe.
            color: Qt.alpha(aura.accent, 0.5 * Math.pow(1 - step, 2.1)
                                         * (0.55 + 0.45 * aura.level) * aura.weight)
        }
    }

    // The core: solid enough to read as a point, which is what tells the user
    // *where* the thing is listening. Scales with the level but never below
    // a size that would make it vanish between words.
    Rectangle {
        readonly property real r: (7 + 5 * aura.level) * aura.presence

        anchors.centerIn: parent
        width: r * 2
        height: r * 2
        radius: r
        antialiasing: true
        color: Qt.alpha(Config.foregroundColor, 0.85 + 0.15 * aura.level)

        // A ring just off the core, so the point still reads as a point on a
        // background that happens to be the same colour as the core
        Rectangle {
            readonly property real r: parent.r + 4 + 3 * aura.level

            anchors.centerIn: parent
            width: r * 2
            height: r * 2
            radius: r
            antialiasing: true
            color: "transparent"
            border.width: 1.5
            border.color: Qt.alpha(aura.accent, 0.55 + 0.35 * aura.level)
        }
    }

    // A thin circle where the bars stand. The bloom has no edge by design and
    // the bars are intermittent, so without this the figure has no outline at
    // all at 1:1 and reads as a blur with something happening in it. One line
    // is enough to make it an object.
    Rectangle {
        readonly property real r: aura.waveRadius

        anchors.centerIn: parent
        width: r * 2
        height: r * 2
        radius: r
        antialiasing: true
        color: "transparent"
        border.width: 1
        border.color: Qt.alpha(aura.accent, (0.3 + 0.3 * aura.level) * aura.weight)
    }

    // ---- wave ----------------------------------------------------------
    //
    // Two bars per band: bar `j` reads band `j` going clockwise from the top,
    // then the same bands in reverse coming back up the other side.
    Repeater {
        model: DictationService.barCount * 2

        Item {
            id: spoke

            required property int index

            readonly property int band: spoke.index < DictationService.barCount
                ? spoke.index
                : DictationService.barCount * 2 - 1 - spoke.index

            readonly property real value: DictationService.bars[spoke.band] || 0

            // A zero-size item rotated about its own corner: the corner sits
            // at the centre of the aura, so the bar below hangs off it at
            // whatever angle this is turned to.
            x: aura.width / 2
            y: aura.height / 2
            width: 0
            height: 0
            transformOrigin: Item.TopLeft
            rotation: spoke.index * 360 / (DictationService.barCount * 2)

            Rectangle {
                readonly property real len: (5 + 34 * spoke.value) * aura.presence

                x: -width / 2
                y: -(aura.waveRadius + height)
                width: 3
                height: len
                radius: 1.5
                antialiasing: true

                // Loud bars brighten rather than only growing, so a peak
                // reads at a glance in a 3px-wide mark
                color: Qt.alpha(aura.accent,
                                (0.6 + 0.4 * spoke.value) * aura.weight)
            }
        }
    }

    // ---- ripples ---------------------------------------------------------
    Repeater {
        model: 3

        Rectangle {
            id: ripple

            required property int index

            // 0 at the wave ring, 1 fully expanded
            property real progress: 0

            readonly property real r: aura.waveRadius + 18 + progress * 128

            anchors.centerIn: parent
            width: r * 2
            height: r * 2
            radius: r
            antialiasing: true

            color: "transparent"
            border.width: 2 * (1 - ripple.progress)
            border.color: Qt.alpha(aura.accent,
                                   0.6 * (1 - ripple.progress)
                                       * (0.4 + 0.6 * aura.level))

            // The stagger is a one-off pause *outside* the loop. Inside it, the
            // pause would be part of every cycle: the three ripples would each
            // breathe on a different period instead of on the same one offset,
            // and the figure would go bare between breaths.
            SequentialAnimation on progress {
                running: DictationService.listening

                PauseAnimation { duration: ripple.index * 700 }

                SequentialAnimation {
                    loops: Animation.Infinite

                    NumberAnimation {
                        from: 0
                        to: 1
                        duration: 2100
                        easing.type: Easing.OutCubic
                    }
                }
            }
        }
    }

    // ---- spark ------------------------------------------------------------
    Item {
        anchors.fill: parent

        NumberAnimation on rotation {
            running: DictationService.listening
            loops: Animation.Infinite
            from: 0
            to: 360
            duration: Config.durationAmbient
        }

        Rectangle {
            readonly property real r: 2 + 1.5 * aura.level

            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height / 2 - aura.waveRadius - 26 - 10 * aura.level
            width: r * 2
            height: r * 2
            radius: r
            antialiasing: true
            color: Qt.alpha(Config.foregroundColor, 0.5 + 0.4 * aura.level)
        }
    }
}
