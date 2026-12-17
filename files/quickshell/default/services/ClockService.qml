pragma Singleton

import Quickshell
import QtQuick

// The shell's one clock.
//
// Two ticks, and the split is the whole point: the island's readouts are
// rendered to the minute, so most of the shell can be driven by a lazy 5s
// pulse — while anything *counting down* needs a second hand, and only while
// it is actually counting. Nothing here runs per frame, and the second tick
// does not run at all when nothing is using it.
Singleton {
    id: root

    // The lazy tick: every readout that shows hours and minutes.
    property date now: new Date()

    // The second hand. Same clock, sampled faster, and separate so a binding
    // that wants minutes is not woken once a second.
    property date second: new Date()

    // Whether anything needs the second hand. Set by whoever is counting —
    // the pomodoro and timer services while they run, and the clock panel
    // while a view with a countdown is on screen — as an *integer* rather
    // than a flag, because two of them can want it at once and the first to
    // finish must not switch it off under the other.
    property int secondsWanted: 0

    function wantSeconds(): void {
        root.secondsWanted++;
    }

    function dropSeconds(): void {
        root.secondsWanted = Math.max(0, root.secondsWanted - 1);
    }

    // ---- the day ----------------------------------------------------------
    //
    // Midnight today, and today's key, both derived from the lazy tick.
    //
    // `todayKey` is what a calendar cell compares itself against, and it is a
    // *string* on purpose: `now` changes every five seconds, so a cell bound to
    // it would re-evaluate all forty-two of them twelve times a minute, forever.
    // A string changes value only when the day does, so the bindings that read
    // it re-evaluate at midnight and never in between — which is also what
    // makes "today" correct in a shell that has been running for a week.
    readonly property string todayKey: Qt.formatDate(root.now, "yyyy-MM-dd")

    readonly property date today: new Date(root.now.getFullYear(),
                                           root.now.getMonth(),
                                           root.now.getDate())

    // Which hour it is, as a key, for exactly the reason `todayKey` is a
    // string: a binding that only cares about the hour must not be woken twelve
    // times a minute to be told the same thing. The weather page's hourly strip
    // is re-cut against this, so a panel left open over lunch stops offering
    // 11:00 as the next hour.
    readonly property string hourKey: Qt.formatDateTime(root.now, "yyyy-MM-dd HH")

    Timer {
        // The clock is only rendered to the minute, so no need to tick
        // every second
        interval: 5000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.now = new Date()
    }

    Timer {
        // Only while something is counting. A countdown reads the wall clock
        // and works out its own remaining time (see TimerService), so this is
        // a *repaint* pulse and not the thing being counted — it can be late,
        // or stop entirely, without the arithmetic drifting.
        interval: 1000
        running: root.secondsWanted > 0
        repeat: true
        triggeredOnStart: true
        onTriggered: root.second = new Date()
    }
}
