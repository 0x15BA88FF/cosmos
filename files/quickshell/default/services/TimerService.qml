pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

import "../config"

// The clock panel's countdown and its stopwatch.
//
// Here rather than in the view because the view is destroyed and rebuilt all
// the time — the island shows on hover and hides on idle — and a timer that
// stopped because the cursor left the island would be useless. Same reason
// RecorderService owns a recording rather than the view that started it
// (DI-016).
//
// **Nothing here counts ticks.** The countdown stores the wall-clock instant it
// ends at and subtracts: `remaining = endAt - Date.now()`. A tick that arrives
// late, or a machine that suspends for an hour, therefore changes nothing about
// the answer — the arithmetic is against the clock, and the only thing the
// per-second pulse does is ask the view to redraw. A timer built the other way
// (subtract 1000ms per tick) drifts by however much the shell was busy and
// loses the whole suspend.
//
// The two are independent on purpose: the mode switch in the view is about
// which one you are *looking at*, not which one exists. Starting a stopwatch
// while a timer runs would otherwise silently throw the timer away.
Singleton {
    id: root

    // ---- the countdown ----------------------------------------------------

    // How long the timer is set for, in ms. The ring's full circle.
    property int duration: Config.timerDefaultMinutes * 60000

    // The instant it ends, as epoch ms; 0 when it is not running.
    property double endAt: 0

    // What was left when it was paused, so resuming is "end at now plus this"
    // rather than a second kind of running state.
    property int pausedRemaining: 0

    readonly property bool running: root.endAt > 0

    // Whether there is a paused countdown waiting, as opposed to a fresh one
    readonly property bool paused:
        !root.running && root.pausedRemaining > 0
            && root.pausedRemaining < root.duration

    // Milliseconds left. Reads the second hand so it re-evaluates once a
    // second while something is counting — the *value* comes from the clock,
    // not from the pulse.
    readonly property int remaining: {
        if (!root.running)
            return root.pausedRemaining;

        const tick = ClockService.second;
        return Math.max(0, root.endAt - Date.now());
    }

    readonly property real progress:
        root.duration > 0 ? 1 - root.remaining / root.duration : 0

    // Fired once when a countdown reaches zero. The alert and the notification
    // hang off this rather than off `running` going false, because stopping a
    // timer by hand must not look like one that finished.
    signal finished(int duration)

    // A *fresh* countdown of `ms`. Sets the length as well as the end, which
    // is why resuming cannot go through here: it has a length already.
    function start(ms: int): void {
        const length = Math.max(1000, Math.round(ms ?? root.duration));

        root.duration = length;
        root.pausedRemaining = 0;
        root.endAt = Date.now() + length;
        root.arm();
    }

    // Continue a paused countdown. Keeps `duration`, which is the whole
    // difference from start(): the ring draws `remaining` against the length
    // the timer was *set* for, so resuming a 60s timer with 58s left must stay
    // "2 seconds in" and not become a fresh 58s one at zero progress. Measured
    // the wrong way round first — resume ran through start(), and the ring
    // snapped back to empty every time it was unpaused.
    function resume(): void {
        if (root.running || root.pausedRemaining <= 0)
            return;

        root.endAt = Date.now() + root.pausedRemaining;
        root.pausedRemaining = 0;
        root.arm();
    }

    // Start, resume or pause — one call, because that is one button.
    function toggle(): void {
        if (root.running) {
            root.pause();
            return;
        }

        if (root.pausedRemaining > 0) {
            root.resume();
            return;
        }

        root.start(root.duration);
    }

    function pause(): void {
        if (!root.running)
            return;

        root.pausedRemaining = root.remaining;
        root.endAt = 0;
        root.disarm();
    }

    function reset(): void {
        root.endAt = 0;
        root.pausedRemaining = 0;
        root.disarm();
    }

    // Add a minute, to a running countdown or a paused one. A finished timer
    // has already been reset, so this starts a fresh minute — which is what
    // pressing "+1 min" on a timer that just went off means.
    function bump(): void {
        const step = Config.timerBumpSeconds * 1000;

        if (root.running) {
            root.duration += step;
            root.endAt += step;
            root.arm();
            return;
        }

        if (root.pausedRemaining > 0) {
            root.duration += step;
            root.pausedRemaining += step;
            return;
        }

        root.start(step);
    }

    // ---- the stopwatch ----------------------------------------------------

    property double startedAt: 0
    property int accumulated: 0

    readonly property bool watchRunning: root.startedAt > 0

    readonly property int elapsed: {
        if (!root.watchRunning)
            return root.accumulated;

        const tick = ClockService.second;
        return root.accumulated + Math.max(0, Date.now() - root.startedAt);
    }

    // The ring wraps once a minute, so it reads as a second hand rather than
    // as progress towards nothing: a stopwatch has no end to be a fraction of.
    readonly property real watchProgress: (root.elapsed % 60000) / 60000

    function watchToggle(): void {
        if (root.watchRunning) {
            root.accumulated = root.elapsed;
            root.startedAt = 0;
            return;
        }

        root.startedAt = Date.now();
    }

    function watchReset(): void {
        root.startedAt = 0;
        root.accumulated = 0;
    }

    // ---- the second hand --------------------------------------------------
    //
    // Asked for only while something is actually counting, and handed back the
    // moment it is not: the shell's 1s pulse does not run when the panel is
    // closed and nothing is going (see ClockService.wantSeconds).
    readonly property bool counting: root.running || root.watchRunning

    onCountingChanged: {
        if (root.counting)
            ClockService.wantSeconds();
        else
            ClockService.dropSeconds();
    }

    // ---- reaching zero ----------------------------------------------------
    //
    // One single-shot timer armed at the remaining time, rather than a poll.
    //
    // It re-checks the clock when it fires and re-arms if it was early, which
    // is what makes it exact: Qt's timers are not promises, and a machine that
    // suspends through the end of a countdown fires this late — late is fine,
    // because the check is against `Date.now()` and not against how many times
    // anything ticked.
    function arm(): void {
        expiry.stop();

        if (!root.running)
            return;

        expiry.interval = Math.max(0, root.endAt - Date.now());
        expiry.start();
    }

    function disarm(): void {
        expiry.stop();
    }

    Timer {
        id: expiry

        repeat: false

        onTriggered: {
            if (!root.running)
                return;

            const left = root.endAt - Date.now();
            if (left > 0) {
                // Fired early — Qt rounds, and a timer armed across a resume
                // can come back a few ms short. Re-arm rather than announcing
                // a countdown that has not finished.
                expiry.interval = left;
                expiry.start();
                return;
            }

            const length = root.duration;

            root.endAt = 0;
            root.pausedRemaining = 0;
            root.finished(length);
        }
    }

    // The shell starting up does not resume anything: a countdown is a thing
    // you set and watch, and one restored from disk hours later would go off
    // for a session that no longer exists. Alarms are the opposite and do
    // persist — see AlarmService.

    IpcHandler {
        target: "timer"

        // quickshell ipc call timer start 300   (seconds)
        function start(seconds: int): void {
            root.start(Math.max(1, seconds) * 1000);
        }

        function toggle(): void { root.toggle(); }
        function resume(): void { root.resume(); }
        function pause(): void { root.pause(); }
        function reset(): void { root.reset(); }
        function bump(): void { root.bump(); }

        function watch(): void { root.watchToggle(); }
        function watchReset(): void { root.watchReset(); }

        // Fire the end of a countdown without waiting for one, so the alert and
        // the notification can be checked in a second rather than in five
        // minutes
        function finish(): void {
            root.endAt = 0;
            root.pausedRemaining = 0;
            root.disarm();
            root.finished(root.duration);
        }

        function state(): string {
            return JSON.stringify({
                running: root.running,
                paused: root.paused,
                duration: root.duration,
                remaining: root.remaining,
                progress: Math.round(root.progress * 1000) / 1000,
                watchRunning: root.watchRunning,
                elapsed: root.elapsed,
                counting: root.counting,
                secondsWanted: ClockService.secondsWanted
            });
        }
    }
}
