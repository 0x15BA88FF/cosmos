import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

// A recording in progress, in the island's default view: a red dot that
// breathes, and a click that opens the control centre where the stop is.
//
// This exists because the actions view does not. A running recording used to
// park the whole island on that view — which is how the stop button stayed
// reachable, and also meant a recording took the island away from whatever you
// had it on. With the actions in the control centre the island has no reason to
// be commandeered, but a recording still must not be invisible: a capture you
// cannot see is the one state in this shell with a real cost attached.
//
// So it is an indicator, next to the others in the compact row, and it follows
// their one rule: each is a summary of a surface and clicking it opens that
// surface. Only it is *conditional* — the row's other four are always there,
// and this one appears when there is something to say and takes its width back
// when there is not.
Item {
    id: root

    signal clicked()

    readonly property bool screen: RecorderService.screenRecording
    readonly property bool audio: RecorderService.audioRecording
    readonly property bool paused: RecorderService.audioPaused

    readonly property bool active: root.screen || root.audio

    // Which glyph: the screen recording wins when both run, because it is the
    // one whose output is expensive to lose.
    //
    // It used to name a catalogue group as well, which the click opened. The
    // click goes to the control centre's Tools page now — where both recordings
    // have a row, each saying what it is doing — so there is nothing left for
    // this indicator to choose between.
    readonly property string glyph: root.screen ? "video" : "mic"

    // Takes no width while nothing is recording, so the default view's row
    // closes over it rather than holding a gap. Animated, so the indicator
    // slides the clock and its neighbours along instead of appearing inside
    // them — the row is a RowLayout, and a width of zero is a layout input it
    // handles for us.
    implicitWidth: root.active ? 24 : 0
    implicitHeight: 24

    visible: implicitWidth > 0.001
    clip: true

    Behavior on implicitWidth {
        NumberAnimation { duration: Config.durationStandard; easing.type: Config.easingStandard }
    }

    scale: area.pressed ? 0.88 : 1

    Behavior on scale {
        NumberAnimation { duration: Config.durationInstant; easing.type: Config.easingStandard }
    }

    // A paused recording holds still. The pulse means "this is running", so
    // leaving it on through a pause would say the wrong thing with the one
    // signal the indicator has.
    //
    // Same shape as NotificationIndicator's critical pulse, including the
    // explicit reset: an `on opacity` animation owns the property it drives,
    // and stopping a loop mid-dip is what left that badge permanently small
    // (DI-040).
    property real pulse: 1

    SequentialAnimation on pulse {
        running: root.active && !root.paused
        loops: Animation.Infinite

        NumberAnimation { to: 0.45; duration: Config.durationPulse; easing.type: Config.easingPulse }
        NumberAnimation { to: 1.0; duration: Config.durationPulse; easing.type: Config.easingPulse }
    }

    onActiveChanged: if (!root.active) root.pulse = 1
    onPausedChanged: if (root.paused) root.pulse = 1

    Rectangle {
        anchors.centerIn: parent

        width: 24
        height: 24
        radius: width / 2

        // The island's danger accent, dimmed to a tint rather than filled:
        // every other indicator in this row is an outline or a glyph on the
        // panel's own ground, and a solid red disc would read as an alert
        // card that had escaped the stack.
        color: Qt.alpha(Config.dangerColor, 0.22 * root.pulse)

        Icon {
            anchors.centerIn: parent

            name: root.glyph
            size: 14
            color: Config.dangerColor
            opacity: 0.55 + 0.45 * root.pulse
        }
    }

    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor

        onClicked: root.clicked()
    }

    Tooltip {
        text: {
            if (root.screen && root.audio)
                return "Recording screen and audio";
            if (root.screen)
                return "Recording the screen";
            if (root.paused)
                return "Audio recording paused";
            return "Recording audio";
        }
    }
}
