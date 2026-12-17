import QtQuick
import QtQuick.Layouts

import "../../common"
import "../../../config"
import "../../../services"

// What the island shows at its home position while it is recording.
//
// Not a fourth cycle view: it *takes the default view's cell* for as long as
// RecorderService has a capture running (see IslandService.views), and gives it
// straight back when the capture ends. The other two cycle views are one scroll
// away throughout, which is the whole difference between this and the view that
// used to exist — that one parked the island on itself from wherever you were,
// for the length of the recording (see RecorderService's note).
//
// Two things per capture and no more: the red button, which says what is being
// captured by the glyph inside it and opens the control centre's Tools page
// where the stop is, and the elapsed time beside it. The glyph is the label —
// a `mic` next to a running clock does not need the word "Audio" under it, and
// the island's home position is read at a glance or not at all.
//
// It reports and it points; it does not control. A stop button here would be a
// second place to end a recording — and the dangerous half of the pair, sitting
// where the island rests and a stray click lands.
//
// Session state is RecorderService's (DI-016): this renders it and owns none.
Item {
    id: root

    readonly property bool screen: RecorderService.screenRecording
    readonly property bool audio: RecorderService.audioRecording
    readonly property bool paused: RecorderService.audioPaused

    // Extra room on the right, where the slot's own padding is not enough.
    //
    // The pill pads both sides equally and the two sides are not equal: the
    // button carries a filled circle that reads as its own edge, while the
    // clock ends in a bare figure with nothing behind it, so the same gap
    // looks tighter after the last digit than before the first. Carried as
    // width the row does not use — the row is anchored left and the view is
    // centred in the pill, so this lands where it is wanted and the slot stays
    // the only thing that knows about padding (DI-017).
    readonly property int trailingPadding: 6

    implicitWidth: row.implicitWidth + root.trailingPadding
    implicitHeight: row.implicitHeight

    // Everything this view does, from either of its buttons: the Tools page is
    // where both recordings have a row, and where everything that stops one is
    function openTools() {
        IslandService.interact();
        IslandService.openControlPage("tools");
    }

    // One capture: the button, and how long it has been going. Declared once
    // and used twice because the screen and the audio readouts differ only in
    // their glyph — and both are shown, side by side, when both run.
    component Session: RowLayout {
        id: session

        required property string glyph
        required property int elapsed
        required property string hint

        // Held still rather than pulsing. The pulse means "this is running",
        // so leaving it on through a pause would say the wrong thing with the
        // one signal this view has that is not a number.
        property bool held: false

        spacing: 7

        // The island's danger accent as a tint rather than a fill: a solid red
        // disc at the island's resting position reads as an alert card that has
        // escaped the stack, where this is the light on a camera.
        IconButton {
            Layout.alignment: Qt.AlignVCenter

            icon: session.glyph
            iconSize: 13
            iconColor: Config.dangerColor
            buttonColor: Qt.alpha(Config.dangerColor,
                                  0.22 * (session.held ? 0.6 : root.pulse))
            hoverColor: Qt.alpha(Config.dangerColor, 0.42)

            onClicked: root.openTools()

            Tooltip { text: session.hint }
        }

        // The thing actually being checked, so it is the one part of the row at
        // full strength. A paused counter dims: it is still true, it is just
        // not moving.
        Text {
            Layout.alignment: Qt.AlignVCenter

            text: RecorderService.elapsedLabel(session.elapsed)
            color: Qt.alpha(Config.foregroundColor, session.held ? 0.55 : 1)
            font.pixelSize: 12
            font.weight: Font.DemiBold
            // Figures that do not change width as they count, so the row holds
            // still instead of nudging its neighbour on every tick
            font.features: ({ "tnum": 1 })
        }
    }

    // One pulse for the whole view, so two running captures breathe together
    // rather than drifting in and out of phase with each other.
    //
    // Reset explicitly when it stops: an `on` animation owns the property it
    // drives, and stopping a loop mid-dip is what once left a badge
    // permanently small (DI-040).
    property real pulse: 1

    SequentialAnimation on pulse {
        running: root.screen || (root.audio && !root.paused)
        loops: Animation.Infinite

        NumberAnimation { to: 0.35; duration: Config.durationPulse; easing.type: Config.easingPulse }
        NumberAnimation { to: 1.0; duration: Config.durationPulse; easing.type: Config.easingPulse }
    }

    onScreenChanged: if (!root.screen && !root.audio) root.pulse = 1
    onAudioChanged: if (!root.screen && !root.audio) root.pulse = 1

    RowLayout {
        id: row

        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: 14

        Session {
            Layout.alignment: Qt.AlignVCenter
            visible: root.screen
            glyph: "video"
            elapsed: RecorderService.screenElapsed
            hint: "Recording the screen — open Tools to stop"
        }

        Session {
            Layout.alignment: Qt.AlignVCenter
            visible: root.audio
            glyph: "mic"
            held: root.paused
            elapsed: RecorderService.audioElapsed
            hint: root.paused
                ? "Audio recording paused — open Tools to stop"
                : "Recording audio — open Tools to stop"
        }
    }
}
