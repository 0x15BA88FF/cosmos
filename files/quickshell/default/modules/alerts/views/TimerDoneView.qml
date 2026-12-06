import QtQuick
import QtQuick.Layouts
import Quickshell.Io

import "../../../config"
import "../../../services"
import "../../common"

// The alert a countdown reaching zero pushes: a side pill saying which timer
// finished, wherever the island happens to be and whether or not the panel is
// open.
//
// It hangs off TimerService's `finished` *signal* rather than off `running`
// going false, which is the distinction that matters: stopping a timer by hand
// must not look like one that ran out. A signal is also how this stays a single
// event — an alert that watched a property would re-announce itself every time
// something else in the service changed.
//
// Critical priority, and a notification with it. A finished timer is the one
// thing in this panel the user explicitly asked to be told about at a specific
// moment, so it preempts whatever OSD happens to be showing, and it survives
// not being looked at.
Item {
    id: root

    // Read as a binding and not only from the handler below, which is what
    // *creates* NotifyService: a QML singleton does not exist until something
    // references it, so without this the service — and its `notify` IPC, which
    // is the only way to check a notification without waiting for a timer —
    // came into being the first time one finished.
    readonly property bool notifies: NotifyService.available

    // What the countdown was set for, so the card can say "5 minutes is up"
    // rather than "a timer is up"
    property int duration: 0

    readonly property string length: {
        const minutes = Math.round(root.duration / 60000);

        if (minutes >= 60) {
            const hours = Math.floor(minutes / 60);
            const rest = minutes % 60;
            return hours + (hours === 1 ? " hour" : " hours")
                + (rest > 0 ? " " + rest + "m" : "");
        }

        if (minutes >= 1)
            return minutes + (minutes === 1 ? " minute" : " minutes");

        return Math.round(root.duration / 1000) + "s";
    }

    Connections {
        target: TimerService

        function onFinished(duration) {
            root.duration = duration;

            AlertService.push("timer-done");
            NotifyService.send("Timer", root.length + " is up", "critical");
        }
    }

    Component {
        id: timerCard

        RowLayout {
            spacing: 8

            Icon {
                name: "timer"
                size: 16
                color: Config.greenColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Timer"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: root.length + " is up"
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
        AlertService.register("timer-done", timerCard, AlertService.critical);

    // Fire the card without waiting out a countdown — the convention every
    // alert in this shell follows, so the look of it can be checked in a
    // second rather than in five minutes.
    IpcHandler {
        target: "alert-timer-done"

        function display(): void {
            root.duration = TimerService.duration;
            AlertService.push("timer-done");
        }
    }
}
