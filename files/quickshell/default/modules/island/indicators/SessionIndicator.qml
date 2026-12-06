import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

// A countdown in progress, beside the clock in the island's default view: a
// small ring and the time left.
//
// The clock panel is a *surface*, and a surface is only on screen while you are
// looking at it — so a timer set there would otherwise be invisible the moment
// the island collapsed, which is the state the island spends nearly all its
// time in. This is the collapsed island's answer to "is anything counting?",
// and clicking it goes back to the view that owns it.
//
// It is conditional, like CaptureIndicator and unlike the row's other widgets:
// it takes no width while nothing is counting, so the pill is exactly as wide
// as it has something to say.
Item {
    id: root

    signal clicked()

    // Which session the pill is showing. The pomodoro outranks the timer when
    // both run: it is the longer commitment, and the one whose phase changing
    // is an event in itself.
    // A ringing alarm outranks both: it is the one thing in this panel that is
    // *happening to you* rather than running in the background, and it is the
    // reason this indicator exists at all — an alert card is gone in seven
    // seconds, and an alarm you slept through needs something still on screen
    // when you look.
    readonly property bool alarm: AlarmService.ringing !== null
    readonly property bool pomodoro: !root.alarm
        && (PomodoroService.running || PomodoroService.paused)
    readonly property bool timer: !root.alarm && !root.pomodoro
        && (TimerService.running || TimerService.paused)

    readonly property bool active: root.alarm || root.pomodoro || root.timer

    readonly property real progress: root.pomodoro
        ? PomodoroService.progress : root.timer ? TimerService.progress : 0

    readonly property int remaining: root.pomodoro
        ? PomodoroService.remaining : root.timer ? TimerService.remaining : 0

    // A ringing alarm shows its own time rather than a countdown — there is
    // nothing to count — so the ring gives way to a bell and the label says
    // when it was set for.
    readonly property string alarmTime: root.alarm
        ? AlarmService.timeWord(AlarmService.ringing) : ""

    // Paused is amber and a break is green, exactly as the panel's own rings
    // are: the island must never be the one place that disagrees about what a
    // colour means.
    readonly property color accent: {
        if (root.alarm)
            return Config.dangerColor;

        if (root.pomodoro) {
            if (PomodoroService.paused)
                return Config.amberColor;
            return PomodoroService.onBreak
                ? Config.greenColor : Config.foregroundColor;
        }

        return root.timer && TimerService.paused
            ? Config.amberColor : Config.foregroundColor;
    }

    // mm:ss, and no hours: a pill is a glance, and a countdown long enough to
    // need an hours field is one the panel is for.
    readonly property string label: {
        if (root.alarm)
            return root.alarmTime;

        const total = Math.max(0, root.remaining);
        const minutes = Math.floor(total / 60000);
        const seconds = Math.floor(total / 1000) % 60;

        if (minutes >= 60)
            return Math.floor(minutes / 60) + "h" + (minutes % 60);

        return minutes + ":" + (seconds < 10 ? "0" : "") + seconds;
    }

    implicitWidth: root.active
        ? Config.clockPillRingSize + 4 + text.implicitWidth : 0

    // The bell takes the ring's place while an alarm is going off, and pulses
    // the way CaptureIndicator's dot does — a thing that is happening now, not
    // a level that is filling.
    property real pulse: 1

    SequentialAnimation on pulse {
        running: root.alarm
        loops: Animation.Infinite

        NumberAnimation { to: 0.4; duration: Config.durationPulse; easing.type: Config.easingPulse }
        NumberAnimation { to: 1.0; duration: Config.durationPulse; easing.type: Config.easingPulse }
    }

    onAlarmChanged: if (!root.alarm) root.pulse = 1
    implicitHeight: 24

    visible: root.implicitWidth > 0.001
    clip: true

    Behavior on implicitWidth {
        NumberAnimation { duration: Config.durationStandard; easing.type: Config.easingStandard }
    }

    scale: area.pressed ? 0.88 : 1

    Behavior on scale {
        NumberAnimation { duration: Config.durationInstant; easing.type: Config.easingStandard }
    }

    ProgressRing {
        id: ring

        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter

        width: Config.clockPillRingSize
        height: Config.clockPillRingSize

        visible: !root.alarm
        thickness: Config.clockPillRingThickness
        progress: root.progress
        color: root.accent
    }

    Icon {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter

        visible: root.alarm
        name: "bell"
        size: Config.clockPillRingSize
        color: Config.dangerColor
        opacity: 0.5 + 0.5 * root.pulse
    }

    Text {
        id: text

        anchors.left: ring.right
        anchors.leftMargin: 4
        anchors.verticalCenter: parent.verticalCenter

        text: root.label
        font.pixelSize: 11
        font.bold: true
        color: root.accent
    }

    MouseArea {
        id: area

        anchors.fill: parent

        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor

        onClicked: root.clicked()
    }

    Tooltip {
        text: root.alarm
            ? (AlarmService.ringing.label !== ""
                ? AlarmService.ringing.label : "Alarm") + " · " + root.alarmTime
            : root.pomodoro
            ? PomodoroService.phaseName
                + (PomodoroService.paused ? " · paused" : "")
            : root.timer
                ? (TimerService.paused ? "Timer paused" : "Timer running")
                : "Session running"
    }
}
