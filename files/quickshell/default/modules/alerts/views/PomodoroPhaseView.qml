import QtQuick
import QtQuick.Layouts
import Quickshell.Io

import "../../../config"
import "../../../services"
import "../../common"

// The alert a pomodoro phase change pushes: a side pill saying what just ended
// and what is now happening, wherever the island is and whether or not the
// panel is open.
//
// The card says the *new* phase and whether it is already counting, because
// that is the whole difference between the two things this alert can mean:
// "your break has started" needs nothing from you, and "focus is up to you"
// is a prompt. PomodoroService hands both over with the signal.
//
// Normal priority rather than critical, unlike the timer's. A phase change is
// a rhythm you are expecting — the next one is twenty-five minutes away —
// where a timer going off is a thing you asked to be interrupted by.
Item {
    id: root

    // Created with the shell so its IPC exists before the first phase change
    // — see the note in TimerDoneView.
    readonly property bool notifies: NotifyService.available

    property string from: ""
    property string to: "focus"
    property bool autoStarted: false

    readonly property bool onBreak: root.to !== "focus"

    function nameFor(phase: string): string {
        if (phase === "short")
            return "Short break";
        if (phase === "long")
            return "Long break";
        return "Focus";
    }

    readonly property string title: root.nameFor(root.to)

    readonly property string detail: {
        if (root.autoStarted)
            return PomodoroService.minutesFor(root.to) + " min, started";

        if (root.onBreak)
            return "Ready when you are";

        return "Start when ready";
    }

    Connections {
        target: PomodoroService

        function onPhaseEnded(from, to, autoStarted) {
            root.from = from;
            root.to = to;
            root.autoStarted = autoStarted;

            AlertService.push("pomodoro-phase");

            NotifyService.send(
                root.nameFor(from) + " done",
                root.title + " · " + root.detail,
                "normal");
        }
    }

    Component {
        id: phaseCard

        RowLayout {
            spacing: 8

            Icon {
                name: root.onBreak ? "coffee" : "timer"
                size: 16
                color: root.onBreak ? Config.greenColor : Config.foregroundColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: root.title
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: root.detail
                color: Config.foregroundColor
                opacity: 0.45
                font.pixelSize: 13
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignRight
                verticalAlignment: Text.AlignVCenter
                Layout.fillWidth: true
            }
        }
    }

    Component.onCompleted:
        AlertService.register("pomodoro-phase", phaseCard, AlertService.normal);

    IpcHandler {
        target: "alert-pomodoro"

        function display(): void {
            AlertService.push("pomodoro-phase");
        }
    }
}
