import QtQuick
import QtQuick.Layouts

import "../indicators"
import "../../../services"

RowLayout {
    id: root

    readonly property int groupGap: 4

    spacing: 0

    RowLayout {
        Layout.alignment: Qt.AlignVCenter
        Layout.rightMargin: root.groupGap
        spacing: 4

        SystemStatusIndicator {
            Layout.alignment: Qt.AlignVCenter
            revealActive: IslandService.shown
            onClicked: IslandService.openStatus()
        }

        // Only there while something is recording, and the one indicator in
        // this row that comes and goes. It opens the control centre on the
        // tiles that stop the recording, which is the same contract its
        // neighbours have: a compact summary, and a click into the surface it
        // summarises.
        CaptureIndicator {
            id: captureIndicator

            Layout.alignment: Qt.AlignVCenter
            onClicked: IslandService.openActions(captureIndicator.group)
        }

        MediaIndicator {
            Layout.alignment: Qt.AlignVCenter
            revealActive: IslandService.shown
            onClicked: {
                IslandService.interact();
                IslandService.expandMedia();
            }
        }
    }

    // The clock is the way into the clock panel: calendar, pomodoro, timer,
    // world clocks, alarms. Same contract as its neighbours — a compact
    // readout, and a click into the surface it summarises.
    TimeIndicator {
        Layout.alignment: Qt.AlignVCenter
        Layout.fillWidth: true
        onClicked: IslandService.openClock()
    }

    // What is counting, if anything. Beside the clock rather than in the
    // right-hand group, because it belongs to the clock: it is the panel the
    // clock opens, reporting itself while that panel is closed.
    SessionIndicator {
        Layout.alignment: Qt.AlignVCenter
        Layout.rightMargin: root.groupGap
        onClicked: {
            IslandService.openClock();
            // Whichever one it is reporting, which is the same priority the
            // indicator itself draws by
            ClockPanelService.showPage(
                AlarmService.ringing !== null ? "alarms"
                    : PomodoroService.running || PomodoroService.paused
                        ? "pomodoro" : "timer");
        }
    }

    RowLayout {
        Layout.alignment: Qt.AlignVCenter
        Layout.leftMargin: root.groupGap
        spacing: 4

        // The compact summary of the radios opens the panel that controls
        // them, exactly as the status indicator opens the status view and the
        // media indicator opens the media card: each compact indicator in this
        // row is the way into its own expanded surface.
        ConnectivityIndicator {
            Layout.alignment: Qt.AlignVCenter
            revealActive: IslandService.shown
            onClicked: IslandService.openControl()
        }

        NotificationIndicator {
            Layout.alignment: Qt.AlignVCenter
            onClicked: {
                NotificationService.togglePanel();
                IslandService.interact();
            }
        }
    }
}
