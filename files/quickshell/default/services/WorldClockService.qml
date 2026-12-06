pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

import "../config"

// What time it is in the cities `Config.worldClocks` names.
//
// **The QML engine has no `Intl`.** Measured: `typeof Intl` is `undefined`, so
// `new Intl.DateTimeFormat(…, { timeZone })` throws and
// `Date.toLocaleString(…, { timeZone })` silently ignores the zone — and
// `Qt.formatDateTime` only ever formats in local time. There is no way to ask
// Qt or JavaScript what time it is in Tokyo.
//
// So the zones are resolved to *UTC offsets* by the one thing on the system
// that does know: `TZ=<zone> date +%z`, for every configured city in a single
// process. A city's time is then arithmetic — `now + (itsOffset - ours)` — and
// formatting it is `Qt.formatDateTime` on the shifted date, which costs
// nothing and happens in the view.
//
// Offsets are re-resolved once an hour, which is what makes this correct across
// daylight saving: a transition shows up within the hour, and a transition is
// not a thing anyone watches happen. One `date` call an hour is the whole cost
// of the view.
Singleton {
    id: root

    // zone -> offset east of UTC, in minutes. "" until the first resolve
    // lands, which is why the view reads `ready` rather than assuming.
    property var offsets: ({})

    readonly property bool ready: Object.keys(root.offsets).length > 0

    // This machine's own offset, east of UTC in minutes. `getTimezoneOffset()`
    // is minutes *behind* UTC and signed the other way round, which is a trap
    // worth naming: for UTC+1 it returns -60.
    readonly property int localOffset: -(new Date()).getTimezoneOffset()

    // The cities, with everything the view draws, rebuilt whenever the offsets
    // or the clock change.
    //
    // Derived here rather than in the view because "what time is it there" is
    // the service's question, and because two views (this one, and anything
    // that wants a city later) would otherwise each do the arithmetic.
    readonly property var cities: {
        const now = ClockService.now;
        const out = [];

        for (const city of Config.worldClocks) {
            const offset = root.offsets[city.zone];
            const known = offset !== undefined;
            const delta = known ? offset - root.localOffset : 0;

            // The shifted instant: its *local* fields then read as that city's
            // wall clock, which is the whole trick.
            const there = new Date(now.getTime() + delta * 60000);

            out.push({
                name: city.name,
                zone: city.zone,
                known: known,
                time: Qt.formatDateTime(there, "HH:mm"),
                // "Today", "Tomorrow" or "Yesterday" — compared as whole days
                // rather than by hours, because a city eleven hours ahead can
                // be "tomorrow" while only a few hours of the day have passed.
                day: root.dayWord(now, there),
                offset: root.offsetWord(delta)
            });
        }

        return out;
    }

    function dayWord(here: date, there: date): string {
        const a = new Date(here.getFullYear(), here.getMonth(), here.getDate());
        const b = new Date(there.getFullYear(), there.getMonth(), there.getDate());

        const days = Math.round((b.getTime() - a.getTime()) / 86400000);

        if (days > 0)
            return days > 1 ? "In " + days + " days" : "Tomorrow";

        if (days < 0)
            return days < -1 ? days * -1 + " days back" : "Yesterday";

        return "Today";
    }

    // "+9h", "-5h", "+5h30" — the difference from *here*, which is the only
    // offset worth showing: a UTC offset is a fact about the city, and what a
    // person wants is how far away it is from them.
    function offsetWord(minutes: int): string {
        if (minutes === 0)
            return "same time";

        const sign = minutes > 0 ? "+" : "-";
        const total = Math.abs(minutes);
        const hours = Math.floor(total / 60);
        const rest = total % 60;

        return sign + hours + "h" + (rest > 0 ? (rest < 10 ? "0" : "") + rest : "");
    }

    // ---- resolving the zones ----------------------------------------------
    //
    // One process for every city, not one each: the shell should not spawn
    // three processes an hour to answer one question. `date +%z` prints
    // "+0900"; a zone the system does not know falls back to UTC rather than
    // failing, which is why `resolved` is reported — a city stuck at +0h with
    // the others correct is a misspelt zone, and that is otherwise invisible.
    function resolve(): void {
        if (probe.running)
            return;

        const zones = Config.worldClocks.map(city => city.zone);
        if (zones.length === 0)
            return;

        // `TZDIR` has to be found first, and that is not a detail.
        //
        // Measured on this machine: the zone database is /etc/zoneinfo (NixOS
        // puts it there), TZDIR is unset, and glibc only looks in
        // /usr/share/zoneinfo by default — so `TZ=Asia/Tokyo date` answered
        // +0000 for every city, confidently and wrongly. Qt says the same
        // thing in its own way at startup ("Unable to determine system time
        // zone"). The first directory that exists wins, so a system with the
        // conventional path needs nothing and this one works.
        //
        // An unknown zone still falls back to UTC rather than failing — which
        // is why `state` reports the offsets it resolved: a city sitting at
        // +0h while the others moved is a misspelt zone, and nothing else
        // would say so.
        probe.command = ["sh", "-c",
            'for d in "$TZDIR" /etc/zoneinfo /usr/share/zoneinfo; do '
            + '[ -n "$d" ] && [ -d "$d" ] && export TZDIR="$d" && break; done; '
            + 'for z in "$@"; do printf "%s %s\\n" "$z" "$(TZ="$z" date +%z)"; done',
            "sh"].concat(zones);

        probe.running = true;
    }

    Process {
        id: probe

        stdout: StdioCollector {
            onStreamFinished: {
                const next = {};

                for (const line of String(this.text).trim().split("\n")) {
                    const parts = line.trim().split(/\s+/);
                    if (parts.length < 2)
                        continue;

                    // "+0930" -> 570, "-0500" -> -300
                    const raw = parts[1];
                    const sign = raw[0] === "-" ? -1 : 1;
                    const hours = parseInt(raw.slice(1, 3), 10);
                    const minutes = parseInt(raw.slice(3, 5), 10);

                    if (isNaN(hours) || isNaN(minutes))
                        continue;

                    next[parts[0]] = sign * (hours * 60 + minutes);
                }

                // Assigned whole rather than merged into, so the `cities`
                // binding re-evaluates: mutating the existing object would
                // change the offsets without redrawing a single row.
                root.offsets = next;
            }
        }
    }

    Component.onCompleted: root.resolve()

    Timer {
        // Hourly. A daylight-saving change is the only thing that moves an
        // offset, and it moves it at a time nobody is watching — so being
        // right within the hour is being right.
        interval: 3600000
        running: true
        repeat: true
        onTriggered: root.resolve()
    }

    IpcHandler {
        target: "worldclock"

        function refresh(): void { root.resolve(); }

        function state(): string {
            return JSON.stringify({
                localOffset: root.localOffset,
                ready: root.ready,
                offsets: root.offsets,
                cities: root.cities
            });
        }
    }
}
