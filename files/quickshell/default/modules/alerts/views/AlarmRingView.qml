import QtQuick
import QtQuick.Layouts
import Quickshell.Io

import "../../../config"
import "../../../services"
import "../../common"

// The alert an alarm pushes when it goes off.
//
// Critical priority, like the timer's and unlike the pomodoro's: an alarm is a
// time you asked to be interrupted at, so it preempts whatever OSD happens to
// be showing and lingers for the critical timeout. It also sends a desktop
// notification at critical urgency, which is the one urgency a do-not-disturb
// is not supposed to hold back — the whole point of an alarm is that it
// arrives.
//
// The island carries a third signal for this one, which the timer does not: a
// bell in the collapsed pill for `Config.alarmRingMinutes` (see
// SessionIndicator). An alert card is gone in seven seconds, and an alarm you
// slept through needs something still there when you look.
Item {
    id: root

    // Created with the shell so its IPC exists before the first ring — see the
    // note in TimerDoneView.
    readonly property bool notifies: NotifyService.available

    property var alarm: null

    readonly property string time: root.alarm !== null
        ? AlarmService.timeWord(root.alarm) : ""

    readonly property string label: root.alarm !== null && root.alarm.label !== ""
        ? root.alarm.label : "Alarm"

    Connections {
        target: AlarmService

        function onRang(alarm) {
            root.alarm = alarm;

            AlertService.push("alarm-ring");
            NotifyService.send(root.label, root.time, "critical");
        }
    }

    Component {
        id: alarmCard

        RowLayout {
            spacing: 8

            Icon {
                name: "alarm-clock"
                size: 16
                color: Config.dangerColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: root.label
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: root.time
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
        AlertService.register("alarm-ring", alarmCard, AlertService.critical);

    IpcHandler {
        target: "alert-alarm"

        function display(): void { AlarmService.ring(AlarmService.alarms[0] ?? null); }
    }
}
