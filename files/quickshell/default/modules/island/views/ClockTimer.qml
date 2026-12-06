// The preset Repeater's delegate reads `root` from this file. Bound makes that
// capture explicit and checked at compile time rather than resolved through the
// creation context at runtime (DI-021), and it declares its model property
// `required`.
pragma ComponentBehavior: Bound

import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

// The clock panel's third view: a countdown, or a stopwatch.
//
// Two modes in one view because they are one question asked in two directions —
// how long until, how long since — and because the controls are the same three
// buttons either way. The mode is the view's own business and lives here; what
// is *running* is TimerService's, so switching modes never stops anything and
// neither does closing the panel.
//
// The layout is pinned rather than stacked: the mode switch at the top, the
// controls at the bottom, the ring centred in what is left, and the presets
// just above the controls. That is what keeps the ring in the same place in
// both modes — a centred column would move it up when the presets row went
// away, and a control that moves when you switch modes reads as a different
// control.
Item {
    id: root

    // Which mode is on screen. Not in the service: it is which of the two you
    // are looking at, not which of them exists.
    property bool stopwatch: false

    readonly property bool running:
        root.stopwatch ? TimerService.watchRunning : TimerService.running

    readonly property real progress:
        root.stopwatch ? TimerService.watchProgress : TimerService.progress

    // ---- what the ring says ----------------------------------------------
    //
    // mm:ss under an hour and h:mm:ss over it, because a countdown of six
    // minutes written 00:06:00 makes you read three fields to find the one
    // that is changing. The stopwatch shows hundredths only while it is
    // stopped: a hundredths field that moves is unreadable at a glance and
    // costs a per-frame repaint to draw, and the one moment the precision
    // matters is when you have stopped it to read it.
    function clock(ms: int, hundredths: bool): string {
        const total = Math.max(0, ms);
        const hours = Math.floor(total / 3600000);
        const minutes = Math.floor(total / 60000) % 60;
        const seconds = Math.floor(total / 1000) % 60;

        const pad = n => (n < 10 ? "0" : "") + n;

        if (hours > 0)
            return hours + ":" + pad(minutes) + ":" + pad(seconds);

        if (hundredths) {
            const cs = Math.floor((total % 1000) / 10);
            return pad(minutes) + ":" + pad(seconds) + "." + pad(cs);
        }

        return pad(minutes) + ":" + pad(seconds);
    }

    readonly property string readout: root.stopwatch
        ? root.clock(TimerService.elapsed, !TimerService.watchRunning)
        : root.clock(TimerService.remaining, false)

    // ---- the mode switch --------------------------------------------------
    //
    // One capsule with two halves rather than two buttons: the choice is
    // between exactly these two things, and a segmented control says that
    // where a pair of buttons says "here are two things you can press".
    Rectangle {
        id: modes

        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter

        width: 160
        height: Config.clockHeaderHeight
        radius: height / 2
        color: Qt.alpha(Config.foregroundColor, 0.08)

        // The lit half, slid rather than swapped, so the switch reads as one
        // control changing state and not as two taking turns
        Rectangle {
            width: parent.width / 2
            height: parent.height
            radius: height / 2
            x: root.stopwatch ? parent.width / 2 : 0
            color: Qt.alpha(Config.foregroundColor, 0.16)

            Behavior on x {
                NumberAnimation {
                    duration: Config.durationQuick
                    easing.type: Config.easingStandard
                }
            }
        }

        Row {
            anchors.fill: parent

            Repeater {
                model: [{ label: "Timer", watch: false },
                        { label: "Stopwatch", watch: true }]

                Item {
                    id: tab

                    required property var modelData

                    readonly property bool current: tab.modelData.watch === root.stopwatch

                    width: modes.width / 2
                    height: modes.height

                    Text {
                        anchors.centerIn: parent

                        text: tab.modelData.label
                        font.pixelSize: 11
                        font.bold: tab.current
                        color: Config.foregroundColor
                        opacity: tab.current ? 1 : 0.5
                    }

                    MouseArea {
                        anchors.fill: parent

                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor

                        property real keyboardRadius: modes.height / 2

                        onClicked: {
                            IslandService.interact();
                            root.stopwatch = tab.modelData.watch;
                        }
                    }
                }
            }
        }
    }

    // ---- the ring ---------------------------------------------------------

    ProgressRing {
        id: ring

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -6

        width: Config.clockRingSize
        height: Config.clockRingSize

        progress: root.progress

        // Amber while a countdown is paused: the ring is holding a position
        // rather than moving through one, and the colour is the only thing
        // that can say so without a second label.
        color: !root.stopwatch && TimerService.paused
            ? Config.amberColor : Config.foregroundColor

        Text {
            anchors.centerIn: parent

            text: root.readout
            font.pixelSize: 24
            font.bold: true
            color: Config.foregroundColor
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.verticalCenter
            anchors.topMargin: 16

            text: root.stopwatch
                ? (TimerService.watchRunning ? "Running" : "Stopped")
                : TimerService.running ? "Counting down"
                    : TimerService.paused ? "Paused"
                        : root.clock(TimerService.duration, false) + " set"
            font.pixelSize: 10
            color: Qt.alpha(Config.foregroundColor, 0.45)
        }
    }

    // ---- the presets ------------------------------------------------------
    //
    // Timer only, and they *set and start* rather than only setting: a preset
    // is the whole gesture ("five minutes from now"), and a row that only
    // loaded a number would need a second press on the same journey.
    Row {
        id: presets

        anchors.bottom: controls.top
        anchors.bottomMargin: 8
        anchors.horizontalCenter: parent.horizontalCenter

        visible: !root.stopwatch
        spacing: 4

        Repeater {
            model: Config.timerPresetMinutes

            Rectangle {
                id: preset

                required property var modelData

                readonly property int ms: preset.modelData * 60000
                readonly property bool current: TimerService.duration === preset.ms

                width: 40
                height: 22
                radius: height / 2

                color: area.containsMouse
                    ? Qt.alpha(Config.foregroundColor, 0.18)
                    : preset.current
                        ? Qt.alpha(Config.foregroundColor, 0.12)
                        : Qt.alpha(Config.foregroundColor, 0.06)

                border.width: preset.current ? 1 : 0
                border.color: Qt.alpha(Config.foregroundColor, 0.4)

                Behavior on color {
                    ColorAnimation {
                        duration: Config.durationQuick
                        easing.type: Config.easingStandard
                    }
                }

                Text {
                    anchors.centerIn: parent

                    text: preset.modelData + "m"
                    font.pixelSize: 11
                    font.bold: preset.current
                    color: Config.foregroundColor
                }

                MouseArea {
                    id: area

                    anchors.fill: parent

                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor

                    property real keyboardRadius: preset.radius

                    onClicked: {
                        IslandService.interact();
                        TimerService.start(preset.ms);
                    }
                }
            }
        }
    }

    // ---- the controls -----------------------------------------------------

    Row {
        id: controls

        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter

        spacing: 8

        IconButton {
            width: 28
            height: 28

            icon: "rotate-ccw"
            iconSize: 14

            onClicked: {
                IslandService.interact();

                if (root.stopwatch)
                    TimerService.watchReset();
                else
                    TimerService.reset();
            }

            Tooltip { text: "Reset" }
        }

        // The primary control, and the only one in the panel drawn at the size
        // of a tile's circle: it is the button you came here to press.
        IconButton {
            width: 34
            height: 34

            icon: root.running ? "pause" : "play"
            iconSize: 16
            buttonColor: Qt.alpha(Config.foregroundColor, 0.9)
            iconColor: Config.backgroundColor

            onClicked: {
                IslandService.interact();

                if (root.stopwatch)
                    TimerService.watchToggle();
                else
                    TimerService.toggle();
            }

            Tooltip { text: root.running ? "Pause" : "Start" }
        }

        // Labelled rather than a plus glyph: "+1m" says what it adds, and a
        // bare plus beside a reset and a play button says only "more".
        //
        // Nothing to add a minute to on a stopwatch, and a control that is
        // there but inert is worse than one that is plainly absent — the same
        // rule the panel applies to hardware that is missing.
        Rectangle {
            width: 36
            height: 28
            radius: height / 2

            visible: !root.stopwatch
            color: bumpArea.containsMouse
                ? Qt.alpha(Config.foregroundColor, 0.26)
                : Qt.alpha(Config.foregroundColor, 0.15)

            Behavior on color {
                ColorAnimation {
                    duration: Config.durationQuick
                    easing.type: Config.easingStandard
                }
            }

            Text {
                anchors.centerIn: parent

                text: "+1m"
                font.pixelSize: 11
                font.bold: true
                color: Config.foregroundColor
            }

            MouseArea {
                id: bumpArea

                anchors.fill: parent

                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor

                property real keyboardRadius: height / 2

                onClicked: {
                    IslandService.interact();
                    TimerService.bump();
                }

                Tooltip { text: "Add a minute" }
            }
        }
    }
}
