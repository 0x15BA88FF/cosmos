// The marker Repeater's delegate reads `root` from this file. Bound makes that
// capture explicit and checked at compile time rather than resolved through the
// creation context at runtime (DI-021), and it declares its `index` required.
pragma ComponentBehavior: Bound

import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

// The clock panel's second view: the pomodoro.
//
// One ring, the phase it is in, and four markers for the cycle. The sequence
// itself — which phase follows which, what counts as a completed session,
// which break starts itself — is PomodoroService's; this draws it and presses
// its three buttons.
//
// Laid out like the timer view and on purpose: the controls pinned at the
// bottom, the markers just above them, the ring centred in what is left. Paging
// between the two should move the *content* and not the furniture.
Item {
    id: root

    readonly property bool running: PomodoroService.running
    readonly property bool paused: PomodoroService.paused
    readonly property bool onBreak: PomodoroService.onBreak

    // Breaks are green and focus is the island's plain foreground, so the ring
    // says which half of the technique you are in before the label is read. A
    // paused phase is amber, exactly as a paused countdown is — the two views
    // must not disagree about what a colour means.
    readonly property color accent: root.paused
        ? Config.amberColor
        : root.onBreak ? Config.greenColor : Config.foregroundColor

    function clock(ms: int): string {
        const total = Math.max(0, ms);
        const minutes = Math.floor(total / 60000);
        const seconds = Math.floor(total / 1000) % 60;

        return minutes + ":" + (seconds < 10 ? "0" : "") + seconds;
    }

    // ---- the ring ---------------------------------------------------------

    ProgressRing {
        id: ring

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -10

        width: Config.clockRingSize
        height: Config.clockRingSize

        progress: PomodoroService.progress
        color: root.accent

        Text {
            anchors.centerIn: parent

            text: root.clock(PomodoroService.remaining)
            font.pixelSize: 24
            font.bold: true
            color: Config.foregroundColor
        }

        // The phase, under the clock inside the ring. The one label here, and
        // it is the phase rather than a running/stopped state: whether it is
        // counting is what the ring and the button already say.
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.verticalCenter
            anchors.topMargin: 16

            text: PomodoroService.phaseName
            font.pixelSize: 10
            font.bold: true
            color: Qt.alpha(root.accent, 0.8)
        }
    }

    // ---- the cycle --------------------------------------------------------
    //
    // One marker per focus session in a cycle, filled as each is completed.
    // Four dots rather than "2/4": the shape of the row *is* the count, and a
    // fraction is a thing you read where a row of markers is a thing you see.
    Row {
        id: markers

        anchors.bottom: controls.top
        anchors.bottomMargin: 10
        anchors.horizontalCenter: parent.horizontalCenter

        spacing: 6

        Repeater {
            model: PomodoroService.cycleLength

            Rectangle {
                id: marker

                required property int index

                readonly property bool done: marker.index < PomodoroService.sessionsDone

                // The session in progress is the one after the last completed
                // marker, and only while focus is actually running: a marker
                // that filled during a break would say the break was the work.
                readonly property bool current:
                    marker.index === PomodoroService.sessionsDone
                    && !PomodoroService.onBreak && PomodoroService.running

                width: 8
                height: 8
                radius: width / 2

                color: marker.done
                    ? Config.foregroundColor
                    : Qt.alpha(Config.foregroundColor, 0.15)

                border.width: marker.current ? 1.5 : 0
                border.color: Qt.alpha(Config.foregroundColor, 0.8)

                Behavior on color {
                    ColorAnimation {
                        duration: Config.durationQuick
                        easing.type: Config.easingStandard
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
                PomodoroService.reset();
            }

            // The cycle's markers survive a reset — it restarts this phase, not
            // your afternoon — and a long press is the way to clear them, which
            // is the same "hold for the destructive half" the island's power
            // actions use.
            longClickEnabled: true
            onLongClicked: {
                IslandService.interact();
                PomodoroService.clearCycle();
            }

            Tooltip { text: "Reset the phase · hold to clear the cycle" }
        }

        IconButton {
            width: 34
            height: 34

            icon: root.running ? "pause" : "play"
            iconSize: 16
            buttonColor: Qt.alpha(root.accent, 0.9)
            iconColor: Config.backgroundColor

            onClicked: {
                IslandService.interact();
                PomodoroService.toggle();
            }

            Tooltip {
                text: root.running ? "Pause" : root.paused ? "Resume" : "Start " + PomodoroService.phaseName.toLowerCase()
            }
        }

        IconButton {
            width: 28
            height: 28

            icon: "skip-forward"
            iconSize: 14

            onClicked: {
                IslandService.interact();
                PomodoroService.skip();
            }

            Tooltip {
                text: root.onBreak ? "Skip to focus" : "Skip to the break"
            }
        }
    }
}
