pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

import "../config"

// The clock panel's alarms: a persisted list, and the thing that rings them.
//
// **Compared against the wall clock, never counted down to.** An alarm is a
// time of day, so every tick asks "is there an occurrence between the last time
// I looked and now?" rather than "has a timer run out". That is what makes a
// machine that suspended through 07:30 ring at 08:00 on resume instead of
// silently skipping the morning — the question is about the clock, and the
// clock kept going while the shell did not.
//
// Each alarm is:
//
//   { id, hour, minute, label, days, enabled, lastFired }
//
// `days` holds weekday numbers **Monday 0 … Sunday 6**, matching the order the
// day selector draws them in — JavaScript's own `getDay()` is Sunday 0, and
// converting once at the boundary is cheaper than reading a UI that disagrees
// with its data. An empty `days` is a one-shot: it rings once and switches
// itself off.
//
// `lastFired` is a minute key ("2026-12-06 07:30"). It is the whole of the "an
// alarm must not fire twice in the same minute" rule: a tick every few seconds
// would otherwise ring four times in the minute it matches, and a catch-up
// after a resume would re-ring an alarm that already went off.
//
// Persisted to `Config.alarmStatePath` by exactly the mechanism TasksService
// uses — fixed path, parse on the file's `loaded` signal, every field
// validated, a corrupt file starts empty.
Singleton {
    id: root

    property var alarms: []

    readonly property int count: root.alarms.length
    readonly property var enabledAlarms: root.alarms.filter(alarm => alarm.enabled)

    // ---- which alarm is next ----------------------------------------------

    // The soonest upcoming occurrence of any enabled alarm, as
    // { alarm, at, inMs }, or null when nothing is on.
    //
    // Recomputed on the minute tick, which is also what keeps the header's
    // countdown honest: it is derived from the clock rather than decremented.
    readonly property var next: {
        const now = ClockService.now;
        let best = null;

        for (const alarm of root.enabledAlarms) {
            const at = root.nextOccurrence(alarm, now);
            if (at === null)
                continue;

            if (best === null || at.getTime() < best.at.getTime())
                best = { alarm: alarm, at: at, inMs: at.getTime() - now.getTime() };
        }

        return best;
    }

    // "in 7h 12m", "in 45m", "in under a minute" — what the header says after
    // the alarm's own label.
    readonly property string nextWord: {
        if (root.next === null)
            return "";

        const minutes = Math.floor(root.next.inMs / 60000);

        if (minutes < 1)
            return "in under a minute";

        if (minutes < 60)
            return "in " + minutes + "m";

        const hours = Math.floor(minutes / 60);
        const rest = minutes % 60;

        if (hours < 24)
            return "in " + hours + "h" + (rest > 0 ? " " + rest + "m" : "");

        const days = Math.floor(hours / 24);
        return "in " + days + (days === 1 ? " day" : " days");
    }

    // Monday 0 … Sunday 6, from a Date. JavaScript counts Sunday as 0, and
    // this is the one place that conversion happens.
    function weekdayOf(when: date): int {
        return (when.getDay() + 6) % 7;
    }

    // The next time this alarm is due, strictly after `from`.
    //
    // Walks up to eight days rather than doing modular arithmetic on the day
    // set: eight comparisons on a handful of alarms once a minute is nothing,
    // and the arithmetic version is where off-by-one bugs live. A one-shot
    // (`days` empty) is due at its time today if that has not passed, and
    // tomorrow otherwise.
    function nextOccurrence(alarm, from: date): var {
        for (let ahead = 0; ahead <= 8; ahead++) {
            const day = new Date(from.getFullYear(), from.getMonth(),
                                 from.getDate() + ahead,
                                 alarm.hour, alarm.minute, 0, 0);

            if (day.getTime() <= from.getTime())
                continue;

            if (alarm.days.length === 0
                    || alarm.days.indexOf(root.weekdayOf(day)) !== -1)
                return day;
        }

        return null;
    }

    // ---- ringing -----------------------------------------------------------

    // The alarm that just went off, and for how long the island says so. Held
    // rather than passed, because the alert card, the notification and the
    // pill all want to name it and they are three different files.
    property var ringing: null

    signal rang(var alarm)

    function ring(alarm): void {
        root.ringing = alarm;
        root.rang(alarm);
        ringHold.restart();
    }

    Timer {
        id: ringHold

        interval: Math.max(1, Config.alarmRingMinutes) * 60000
        repeat: false
        onTriggered: root.ringing = null
    }

    // The last moment the alarms were checked. Not persisted: a shell that has
    // just started has not *missed* anything — it was not there — and firing
    // this morning's alarm because the machine rebooted at lunchtime would be
    // noise rather than a reminder. A suspend keeps the shell alive, so this
    // survives exactly the case the catch-up is for.
    property double lastCheck: Date.now()

    // A minute key, which is what `lastFired` stores and compares.
    function keyOf(when: date): string {
        return Qt.formatDateTime(when, "yyyy-MM-dd HH:mm");
    }

    // Every tick: ring anything whose time fell between the last check and now.
    //
    // `ClockService.now` is a 5s pulse, so an alarm rings within five seconds
    // of its minute — and the minute key is what stops those five seconds
    // becoming several rings.
    function check(): void {
        const now = ClockService.now;
        const nowMs = now.getTime();
        const since = root.lastCheck;

        root.lastCheck = nowMs;

        if (root.enabledAlarms.length === 0)
            return;

        // How far back a missed alarm is still worth ringing. A lid closed at
        // 23:00 and opened at 07:40 should ring the 07:30 alarm; the same lid
        // opened at 16:00 should not.
        const catchUp = Math.max(0, Config.alarmCatchUpMinutes) * 60000;
        const floor = Math.max(since, nowMs - catchUp);

        let changed = false;
        const next = [];

        for (const alarm of root.alarms) {
            if (!alarm.enabled) {
                next.push(alarm);
                continue;
            }

            // The most recent occurrence at or before now, found by walking
            // back from today — the mirror of nextOccurrence().
            let due = null;

            for (let back = 0; back <= 8 && due === null; back++) {
                const day = new Date(now.getFullYear(), now.getMonth(),
                                     now.getDate() - back,
                                     alarm.hour, alarm.minute, 0, 0);

                if (day.getTime() > nowMs)
                    continue;

                if (alarm.days.length === 0
                        || alarm.days.indexOf(root.weekdayOf(day)) !== -1)
                    due = day;
            }

            const key = due !== null ? root.keyOf(due) : "";

            if (due === null || due.getTime() < floor || alarm.lastFired === key) {
                next.push(alarm);
                continue;
            }

            changed = true;

            // A one-shot has served its purpose and switches itself off, which
            // is the difference between "every Tuesday" and "tomorrow".
            next.push({
                id: alarm.id,
                hour: alarm.hour,
                minute: alarm.minute,
                label: alarm.label,
                days: alarm.days,
                enabled: alarm.days.length > 0,
                lastFired: key
            });

            root.ring(alarm);
        }

        if (changed) {
            root.alarms = next;
            root.save();
        }
    }

    // The clock drives the check rather than a timer of this service's own:
    // one pulse in the shell, and everything that cares about the minute hangs
    // off it (see ClockService).
    Connections {
        target: ClockService

        function onNowChanged() { root.check(); }
    }

    // ---- editing the list --------------------------------------------------

    function add(hour: int, minute: int, label: string, days: var): int {
        const alarm = {
            id: root.nextId(),
            hour: Math.max(0, Math.min(23, Math.round(hour))),
            minute: Math.max(0, Math.min(59, Math.round(minute))),
            label: String(label ?? "").trim(),
            days: root.cleanDays(days),
            enabled: true,
            // Never "already fired today": an alarm added at 07:00 for 07:30
            // must ring in half an hour.
            lastFired: ""
        };

        root.alarms = root.alarms.concat([alarm]).sort(root.byTime);
        root.save();
        return alarm.id;
    }

    function remove(alarmId: int): void {
        root.alarms = root.alarms.filter(alarm => alarm.id !== alarmId);
        root.save();
    }

    function setEnabled(alarmId: int, on: bool): void {
        root.alarms = root.alarms.map(alarm => alarm.id === alarmId
            ? {
                id: alarm.id, hour: alarm.hour, minute: alarm.minute,
                label: alarm.label, days: alarm.days,
                enabled: on === true,
                // `lastFired` survives the switch, both ways. "An alarm must
                // not fire twice in the same minute" is the rule, and clearing
                // this on enable broke it: off and on again inside the ringing
                // minute would ring a second time. Nothing is lost by keeping
                // it — an alarm enabled *during* its own minute does not ring
                // anyway, because the check only fires occurrences later than
                // the last look (see check()).
                lastFired: alarm.lastFired
              }
            : alarm);

        root.save();
    }

    function toggleEnabled(alarmId: int): void {
        const alarm = root.alarms.find(item => item.id === alarmId);
        if (alarm !== undefined)
            root.setEnabled(alarmId, !alarm.enabled);
    }

    function byTime(a, b): int {
        return (a.hour * 60 + a.minute) - (b.hour * 60 + b.minute);
    }

    function cleanDays(days: var): var {
        if (!days)
            return [];

        const out = [];

        for (const day of days) {
            const value = Math.round(day);
            if (value >= 0 && value <= 6 && out.indexOf(value) === -1)
                out.push(value);
        }

        return out.sort((a, b) => a - b);
    }

    function nextId(): int {
        let top = 0;

        for (const alarm of root.alarms)
            top = Math.max(top, alarm.id);

        return top + 1;
    }

    // ---- how a repeat reads ------------------------------------------------

    readonly property var dayNames: ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    // "Every day", "Weekdays", "Weekends", "Once", or the days themselves.
    //
    // The three named sets are worth special-casing because they are what
    // people actually choose, and "Mon, Tue, Wed, Thu, Fri" is five words for
    // one idea.
    function repeatWord(days: var): string {
        const set = root.cleanDays(days);

        if (set.length === 0)
            return "Once";

        if (set.length === 7)
            return "Every day";

        if (set.length === 5 && set.join() === "0,1,2,3,4")
            return "Weekdays";

        if (set.length === 2 && set.join() === "5,6")
            return "Weekends";

        return set.map(day => root.dayNames[day]).join(", ");
    }

    function timeWord(alarm): string {
        const pad = n => (n < 10 ? "0" : "") + n;
        return pad(alarm.hour) + ":" + pad(alarm.minute);
    }

    // ---- persistence -------------------------------------------------------

    function save(): void {
        file.setText(JSON.stringify({ alarms: root.alarms }));
    }

    function load(): void {
        const text = file.text();

        if (!text || text.trim() === "") {
            root.alarms = [];
            return;
        }

        try {
            const data = JSON.parse(text);
            const list = data && data.alarms ? data.alarms : [];

            root.alarms = list
                .filter(alarm => alarm
                    && typeof alarm.hour === "number"
                    && typeof alarm.minute === "number"
                    && alarm.hour >= 0 && alarm.hour <= 23
                    && alarm.minute >= 0 && alarm.minute <= 59)
                .map((alarm, index) => ({
                    id: typeof alarm.id === "number" ? alarm.id : index + 1,
                    hour: Math.round(alarm.hour),
                    minute: Math.round(alarm.minute),
                    label: typeof alarm.label === "string" ? alarm.label : "",
                    days: root.cleanDays(alarm.days),
                    enabled: alarm.enabled !== false,
                    lastFired: typeof alarm.lastFired === "string"
                        ? alarm.lastFired : ""
                }))
                .sort(root.byTime);
        } catch (error) {
            console.warn("AlarmService: " + Config.alarmStatePath
                + " is not valid JSON, starting empty (" + error + ")");
            root.alarms = [];
        }
    }

    Component.onCompleted: {
        Quickshell.execDetached(["mkdir", "-p", Config.cosmosStateDir]);
        root.load();
    }

    Connections {
        target: file

        function onLoaded() { root.load(); }
    }

    FileView {
        id: file

        path: Config.alarmStatePath

        blockLoading: true
        atomicWrites: true
        watchChanges: false
        printErrors: false
    }

    IpcHandler {
        target: "alarm"

        // quickshell ipc call alarm add 7 30 "Wake up" 0,1,2,3,4
        function add(hour: int, minute: int, label: string, days: string): int {
            const set = String(days ?? "").split(",")
                .map(part => parseInt(part.trim(), 10))
                .filter(value => !isNaN(value));

            return root.add(hour, minute, String(label ?? ""), set);
        }

        function remove(alarmId: int): void { root.remove(alarmId); }
        function toggle(alarmId: int): void { root.toggleEnabled(alarmId); }
        function reload(): void { file.reload(); }

        // Ring the first alarm, or a stand-in, without waiting for its time —
        // which is also what the panel's own "test ring" does. The island's
        // alerts all have one of these (see the agent guide).
        function test(): void {
            root.ring(root.alarms.length > 0
                ? root.alarms[0]
                : { id: 0, hour: ClockService.now.getHours(),
                    minute: ClockService.now.getMinutes(),
                    label: "Test alarm", days: [], enabled: true, lastFired: "" });
        }

        // Pretend the last check was `minutes` ago, so the catch-up path can be
        // exercised without suspending the machine
        function rewind(minutes: int): void {
            root.lastCheck = Date.now() - Math.max(0, minutes) * 60000;
        }

        function state(): string {
            return JSON.stringify({
                path: Config.alarmStatePath,
                count: root.count,
                enabled: root.enabledAlarms.length,
                next: root.next === null ? null : {
                    id: root.next.alarm.id,
                    label: root.next.alarm.label,
                    at: root.keyOf(root.next.at),
                    word: root.nextWord
                },
                ringing: root.ringing === null ? null : root.ringing.label,
                alarms: root.alarms.map(alarm => ({
                    id: alarm.id,
                    time: root.timeWord(alarm),
                    label: alarm.label,
                    repeat: root.repeatWord(alarm.days),
                    days: alarm.days,
                    enabled: alarm.enabled,
                    lastFired: alarm.lastFired
                }))
            });
        }
    }
}
