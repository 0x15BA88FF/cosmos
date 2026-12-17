pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

import "../config"

// What time it is in the cities the world-clocks page lists — `Config.worldClocks`
// seeds that list on a first run, and the page owns it from then on.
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

    // ---- the cities that are on the page --------------------------------
    //
    // `{ name, zone }`, persisted, and seeded from `Config.worldClocks` the
    // first time the shell runs. The config entry is the *default* rather than
    // the setting now that the page has a plus on it — a list you can add to
    // from the panel and that reverts on restart would be worse than no plus.
    //
    // A fixed path and not `Quickshell.stateDir` for the reason the alarms and
    // tasks use one: that directory is hashed per config path, so running this
    // shell by path instead of by name would hand it a different, empty list.
    property var chosen: []

    // Whether the first load has happened. Without it the seed below cannot
    // tell "no file yet" from "a list the user emptied", and a page you cleared
    // on purpose would refill itself on the next start.
    property bool loaded: false

    function add(name: string, zone: string): bool {
        const z = String(zone ?? "").trim();
        if (z === "")
            return false;

        // One row per zone. Two names for the same offset is two rows saying
        // the same number, which is the one thing a list of clocks must not do.
        for (const city of root.chosen) {
            if (city.zone === z)
                return false;
        }

        const next = root.chosen.slice();
        next.push({ name: String(name ?? "").trim() || root.zoneWord(z), zone: z });

        root.chosen = next;
        root.save();

        // The new zone has no offset yet, so the row would draw "--:--" until
        // the hourly timer came round. One process, now.
        root.resolve();
        return true;
    }

    function remove(zone: string): void {
        root.chosen = root.chosen.filter(city => city.zone !== String(zone ?? ""));
        root.save();
    }

    // "Europe/London" -> "London", "America/New_York" -> "New York". The name
    // a city gets when it is added from the picker, where the zone is all the
    // user chose — the field is a search over zone *paths*, so the last segment
    // is the part they were actually typing.
    function zoneWord(zone: string): string {
        const parts = String(zone ?? "").split("/");
        return parts[parts.length - 1].replace(/_/g, " ");
    }

    // zone -> offset east of UTC, in minutes. "" until the first resolve
    // lands, which is why the view reads `ready` rather than assuming.
    property var offsets: ({})

    readonly property bool ready: Object.keys(root.offsets).length > 0

    // Whether the zone probe is out. The bar's refresh button spins on this,
    // the same way the weather's does on its fetch — `Process.running` and not
    // a flag of our own, so nothing here can guess wrong about a duration.
    readonly property bool resolving: probe.running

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

        for (const city of root.chosen) {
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

        const zones = root.chosen.map(city => city.zone);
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

    // ---- persistence ------------------------------------------------------

    function save(): void {
        file.setText(JSON.stringify({ cities: root.chosen }));
    }

    function load(): void {
        const text = file.text();

        if (!text || text.trim() === "") {
            // First run: the config list is the seed, and writing it out
            // immediately is what makes the *next* start read a file rather
            // than seed again — so a city removed from a seeded list stays
            // removed.
            root.chosen = Config.worldClocks.map(
                city => ({ name: String(city.name), zone: String(city.zone) }));
            root.loaded = true;
            root.save();
            root.resolve();
            return;
        }

        try {
            const data = JSON.parse(text);
            const list = data && data.cities ? data.cities : [];

            root.chosen = list
                .filter(city => city && typeof city.zone === "string"
                    && city.zone.trim() !== "")
                .map(city => ({
                    name: typeof city.name === "string" && city.name !== ""
                        ? city.name : root.zoneWord(city.zone),
                    zone: String(city.zone)
                }));
        } catch (error) {
            console.warn("WorldClockService: " + Config.worldClockStatePath
                + " is not valid JSON, falling back to Config.worldClocks ("
                + error + ")");
            root.chosen = Config.worldClocks.map(
                city => ({ name: String(city.name), zone: String(city.zone) }));
        }

        root.loaded = true;
        root.resolve();
    }

    Connections {
        target: file

        function onLoaded() { root.load(); }
    }

    FileView {
        id: file

        path: Config.worldClockStatePath

        blockLoading: true
        atomicWrites: true
        watchChanges: false
        printErrors: false
    }

    // ---- the zones the system knows --------------------------------------
    //
    // Every IANA zone under the database directory, as "Area/City" paths, for
    // the page's add form to search. Listed once on first ask rather than at
    // startup: it is ~600 strings that a shell which never opens that form
    // should not be carrying, and the directory walk is a process.
    //
    // The same TZDIR dance `resolve()` does below, and for the same measured
    // reason — on this machine the database is /etc/zoneinfo and TZDIR is unset.
    property var zones: []

    readonly property bool zonesReady: root.zones.length > 0

    function listZones(): void {
        if (root.zonesReady || catalogue.running)
            return;

        // `posix/` and `right/` are the whole database over again — the same
        // zones with and without leap seconds — and `SystemV/` is a set of
        // 1980s aliases. Left in, the catalogue is 1749 entries and a search
        // for "york" answers with America/New_York three times. Measured: 1749
        // down to 597.
        //
        // `grep "/"` then drops the handful of bare legacy names at the top
        // level (EST, GMT, Zulu): an Area/City path is what a row is named
        // from, and a zone with no area has no city to call itself.
        catalogue.command = ["sh", "-c",
            'for d in "$TZDIR" /etc/zoneinfo /usr/share/zoneinfo; do '
            + '[ -n "$d" ] && [ -d "$d" ] && '
            + 'find -L "$d" -type f -not -name "*.tab" -not -name "leapseconds" '
            + '-not -name "tzdata.zi" -not -name "*.list" '
            + '-not -path "*/posix/*" -not -path "*/right/*" '
            + '-not -path "*/SystemV/*" '
            + '| sed "s|^$d/||" | grep "/" | sort && break; done'];

        catalogue.running = true;
    }

    // The zones matching what has been typed, best first. Case-insensitive and
    // matched on the whole path, so "york" finds America/New_York and "euro"
    // finds the continent — and a zone whose *city* starts with the term beats
    // one that merely contains it somewhere.
    function searchZones(term: string): var {
        const q = String(term ?? "").trim().toLowerCase().replace(/ /g, "_");
        const out = [];

        for (const zone of root.zones) {
            const lower = zone.toLowerCase();
            if (q !== "" && lower.indexOf(q) === -1)
                continue;

            const city = lower.split("/").pop();
            out.push({ zone: zone, rank: city.indexOf(q) === 0 ? 0 : 1 });

            if (out.length > 400)
                break;
        }

        out.sort((a, b) => a.rank - b.rank || (a.zone < b.zone ? -1 : 1));

        return out.slice(0, Config.clockZoneMaxRows).map(hit => hit.zone);
    }

    Process {
        id: catalogue

        stdout: StdioCollector {
            onStreamFinished: {
                const lines = String(this.text).trim();
                root.zones = lines === "" ? [] : lines.split("\n");
            }
        }
    }

    Component.onCompleted: {
        Quickshell.execDetached(["mkdir", "-p", Config.cosmosStateDir]);
        root.load();
    }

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

        // quickshell ipc call worldclock add "Lagos" "Africa/Lagos"
        function add(name: string, zone: string): bool {
            return root.add(String(name), String(zone));
        }

        function remove(zone: string): void { root.remove(String(zone)); }

        // Populate the zone catalogue, which is otherwise only listed when the
        // add form opens. Asynchronous — look at `state` a moment later.
        function zones(): void { root.listZones(); }

        function search(term: string): string {
            return JSON.stringify(root.searchZones(String(term)));
        }

        function reload(): void { file.reload(); }

        function state(): string {
            return JSON.stringify({
                localOffset: root.localOffset,
                ready: root.ready,
                resolving: root.resolving,
                loaded: root.loaded,
                offsets: root.offsets,
                chosen: root.chosen,
                zoneCount: root.zones.length,
                cities: root.cities
            });
        }
    }
}
