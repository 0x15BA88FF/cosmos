// The preset Repeater's delegate reads `root` from this file. Bound makes that
// capture explicit and checked at compile time rather than resolved through the
// creation context at runtime (DI-021), and it declares its model property
// `required`.
pragma ComponentBehavior: Bound

import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

// The clock panel's third view: a countdown.
//
// The layout is pinned rather than stacked — the controls at the bottom, the
// presets just above them, the ring centred in what is left — so nothing moves
// when the numbers change. A centred column would shift the ring every time the
// readout went from four digits to five.
//
// What is *running* is TimerService's, not this view's: the panel is destroyed
// and rebuilt constantly, and a countdown that stopped because the island hid
// would be useless (DI-016).
Item {
    id: root

    readonly property bool running: TimerService.running

    readonly property real progress: TimerService.progress

    // ---- what the ring says ----------------------------------------------
    //
    // mm:ss under an hour and h:mm:ss over it, because a countdown of six
    // minutes written 00:06:00 makes you read three fields to find the one
    // that is changing.
    function clock(ms: int): string {
        const total = Math.max(0, ms);
        const hours = Math.floor(total / 3600000);
        const minutes = Math.floor(total / 60000) % 60;
        const seconds = Math.floor(total / 1000) % 60;

        const pad = n => (n < 10 ? "0" : "") + n;

        if (hours > 0)
            return hours + ":" + pad(minutes) + ":" + pad(seconds);

        return pad(minutes) + ":" + pad(seconds);
    }

    readonly property string readout: root.clock(TimerService.remaining)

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
        color: TimerService.paused ? Config.amberColor : Config.foregroundColor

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

            text: TimerService.running ? "Counting down"
                : TimerService.paused ? "Paused"
                    : root.clock(TimerService.duration) + " set"
            font.pixelSize: 10
            color: Qt.alpha(Config.foregroundColor, 0.45)
        }
    }

    // ---- the presets ------------------------------------------------------
    //
    // They *set and start* rather than only setting: a preset is the whole
    // gesture ("five minutes from now"), and a row that only loaded a number
    // would need a second press on the same journey.
    Row {
        id: presets

        anchors.bottom: controls.top
        anchors.bottomMargin: 8
        anchors.horizontalCenter: parent.horizontalCenter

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
                TimerService.toggle();
            }

            Tooltip { text: root.running ? "Pause" : "Start" }
        }

        // Labelled rather than a plus glyph: "+1m" says what it adds, and a
        // bare plus beside a reset and a play button says only "more".
        Rectangle {
            width: 36
            height: 28
            radius: height / 2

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
