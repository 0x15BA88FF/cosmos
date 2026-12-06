pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

import "../config"

// The pomodoro: focus, a short break, and a long one after every fourth focus
// session.
//
// Built on the same arithmetic as TimerService and for the same reasons — an
// end instant rather than a tick count, so lag and suspend cannot make it
// drift, and a service rather than a view, so a session survives the island
// hiding (DI-016). What is different is that it is a *sequence*: a phase
// ending decides which phase comes next, and whether that one starts itself.
//
// The rule, which is the technique's and not ours:
//
//   focus ends   -> credit the session, start the break *immediately*. The
//                   break is part of the method, not a suggestion, and a break
//                   you have to press play for is a break you skip.
//   break ends   -> stop. The next focus session is a decision, and starting
//                   one for you would be the panel deciding when you go back
//                   to work.
//
// Durations and the cycle length are Config's (`pomodoroFocusMinutes` and
// friends), so changing them is editing one number in one file.
Singleton {
    id: root

    // "focus", "short" or "long". There is always a phase — a stopped pomodoro
    // is a phase waiting to be started, not the absence of one, which is what
    // lets the ring and the label say something before the first press.
    property string phase: "focus"

    // Focus sessions completed in this cycle, 0..cycleLength. The markers under
    // the ring count these.
    property int sessionsDone: 0

    property double endAt: 0
    property int pausedRemaining: 0

    readonly property bool running: root.endAt > 0

    readonly property bool paused:
        !root.running && root.pausedRemaining > 0

    readonly property int cycleLength: Math.max(1, Config.pomodoroCycleLength)

    // ---- the phases -------------------------------------------------------

    function minutesFor(phase: string): int {
        if (phase === "short")
            return Config.pomodoroShortBreakMinutes;
        if (phase === "long")
            return Config.pomodoroLongBreakMinutes;
        return Config.pomodoroFocusMinutes;
    }

    function lengthFor(phase: string): int {
        return Math.max(1, root.minutesFor(phase)) * 60000;
    }

    readonly property int duration: root.lengthFor(root.phase)

    readonly property string phaseName:
        root.phase === "short" ? "Short break"
            : root.phase === "long" ? "Long break" : "Focus"

    readonly property bool onBreak: root.phase !== "focus"

    // Which phase follows this one. A focus session is followed by the long
    // break when it *completes* the cycle — counted after the credit, so the
    // fourth focus leads to the long one.
    //
    // `credited > 0` is not redundant: `skip()` passes the uncredited count,
    // because a skipped session is not one you did — and zero is divisible by
    // four, so without this, skipping the very first focus session of the day
    // handed out a fifteen-minute long break. Measured, not reasoned about.
    function nextPhase(from: string, credited: int): string {
        if (from !== "focus")
            return "focus";

        return credited > 0 && credited % root.cycleLength === 0
            ? "long" : "short";
    }

    readonly property int remaining: {
        if (!root.running)
            return root.pausedRemaining > 0 ? root.pausedRemaining : root.duration;

        const tick = ClockService.second;
        return Math.max(0, root.endAt - Date.now());
    }

    readonly property real progress:
        root.duration > 0 ? 1 - root.remaining / root.duration : 0

    // A phase ended and another took its place. `autoStarted` says whether the
    // new one is already counting, because that is the difference between "your
    // break has begun" and "press play when you are ready" — and the alert says
    // one of those two things.
    //
    // Named for the *end* and not the change, because `phaseChanged` is already
    // taken: `property string phase` generates it as its own change signal, and
    // declaring both is a compile error ("invalid override of property change
    // signal"). Which is the better name anyway — this fires when a phase runs
    // out, and the property changing is a consequence.
    signal phaseEnded(string from, string to, bool autoStarted)

    // ---- driving it -------------------------------------------------------

    function start(): void {
        if (root.running)
            return;

        const left = root.pausedRemaining > 0 ? root.pausedRemaining : root.duration;

        root.pausedRemaining = 0;
        root.endAt = Date.now() + left;
        root.arm();
    }

    function pause(): void {
        if (!root.running)
            return;

        root.pausedRemaining = root.remaining;
        root.endAt = 0;
        root.disarm();
    }

    function toggle(): void {
        if (root.running)
            root.pause();
        else
            root.start();
    }

    // Back to the beginning of *this phase*, stopped.
    //
    // The cycle's count survives it, deliberately: the markers are an
    // afternoon's work and a button that restarts the current timer must not
    // also throw that away. `clearCycle()` is the separate, explicit way to
    // start over.
    function reset(): void {
        root.endAt = 0;
        root.pausedRemaining = 0;
        root.disarm();
    }

    function clearCycle(): void {
        root.reset();
        root.phase = "focus";
        root.sessionsDone = 0;
    }

    // Move to the next phase without finishing this one.
    //
    // A skipped focus session is *not* credited — the markers say what you did,
    // not what you started — and the phase it lands on is left stopped, because
    // a skip is "I am moving on", not "begin the next thing now". That is the
    // one place this differs from a phase that completes.
    function skip(): void {
        const from = root.phase;

        root.reset();
        root.phase = root.nextPhase(from, root.sessionsDone);
        root.phaseEnded(from, root.phase, false);
    }

    // A phase ran out. The credit, the next phase, and whether it starts
    // itself all follow the rule at the top of this file.
    function complete(): void {
        const from = root.phase;

        root.endAt = 0;
        root.pausedRemaining = 0;
        root.disarm();

        if (from === "focus") {
            root.sessionsDone = root.sessionsDone + 1;
            root.phase = root.nextPhase(from, root.sessionsDone);

            // Straight into the break
            root.start();
            root.phaseEnded(from, root.phase, true);
            return;
        }

        // A long break closes the cycle, so the markers start over for the
        // next one rather than staying full for the rest of the day.
        if (from === "long")
            root.sessionsDone = 0;

        root.phase = "focus";
        root.phaseEnded(from, root.phase, false);
    }

    // ---- the second hand --------------------------------------------------

    onRunningChanged: {
        if (root.running)
            ClockService.wantSeconds();
        else
            ClockService.dropSeconds();
    }

    // ---- reaching zero ----------------------------------------------------
    //
    // The same single-shot-armed-at-the-end approach TimerService uses, with
    // the same re-check: a phase that ran out while the machine was asleep
    // fires on resume rather than being lost, because the question asked is
    // "what does the clock say" and not "how many times did anything tick".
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
                expiry.interval = left;
                expiry.start();
                return;
            }

            root.complete();
        }
    }

    IpcHandler {
        target: "pomodoro"

        function toggle(): void { root.toggle(); }
        function start(): void { root.start(); }
        function pause(): void { root.pause(); }
        function reset(): void { root.reset(); }
        function skip(): void { root.skip(); }
        function clearCycle(): void { root.clearCycle(); }

        // End the current phase now, so the sequence and its alert can be
        // checked without sitting through twenty-five minutes
        function finish(): void { root.complete(); }

        function state(): string {
            return JSON.stringify({
                phase: root.phase,
                phaseName: root.phaseName,
                onBreak: root.onBreak,
                running: root.running,
                paused: root.paused,
                sessionsDone: root.sessionsDone,
                cycleLength: root.cycleLength,
                duration: root.duration,
                remaining: root.remaining,
                progress: Math.round(root.progress * 1000) / 1000,
                secondsWanted: ClockService.secondsWanted
            });
        }
    }
}
