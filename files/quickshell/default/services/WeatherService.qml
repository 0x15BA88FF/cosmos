pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

import "../config"

// What the weather is doing, for the clock panel's weather page and for the
// collapsed island's pill.
//
// One `curl` to Open-Meteo per refresh, parsed here. Open-Meteo because it is
// the one forecast API that needs no key — a key committed to a Nix checkout is
// a key in the world, and a weather panel is not worth a secret — and over
// `curl` rather than Qt's networking because a Quickshell singleton has no
// XMLHttpRequest worth relying on and every other outside fact in this shell
// already arrives through a Process (see WorldClockService, TailscaleService).
//
// **The last reading is cached to disk**, and that is the one thing here that
// is not obvious. Every other service in this panel persists what the user
// *wrote*; this persists what the network *said*, which is normally a smell.
// What it buys is the first frame: the island's pill shows the temperature, and
// a shell that had just started would otherwise draw a dash there for as long
// as the fetch takes — and for the whole session on a machine with no network.
// A reading with its age attached is a better answer than no reading, which is
// why `stale` is published and the page says "3h old" rather than hiding it.
//
// Nothing in here is a view's state. The page is destroyed whenever the island
// hides (DI-016), and a forecast must not be re-fetched because the cursor left
// the island.
Singleton {
    id: root

    // ---- what is known ----------------------------------------------------
    //
    // One object rather than a field per number, because a reading is atomic:
    // a temperature from this fetch beside a condition code from the last one
    // is a reading of a moment that never happened. Assigned whole, so every
    // binding on it re-evaluates together.
    //
    // `null` until the cache or the first fetch lands — which the views read
    // through `ready` rather than testing themselves.
    property var current: null

    // One entry per day, today first: { key, label, code, high, low, rain }.
    property var days: []

    // One entry per hour from the next one on:
    // { key, label, code, temp, rain, day }.
    property var hours: []

    // When the reading in hand was taken, as epoch ms. 0 for "never".
    property double fetchedAt: 0

    // Whether the last fetch failed. Kept separately from `current` because a
    // failed refresh does not throw away a good reading — it is the reason the
    // page can say "could not refresh" while still showing yesterday evening.
    property bool failed: false

    readonly property bool ready: root.current !== null

    readonly property bool loading: fetch.running

    // How old the reading is, in minutes, recomputed as the clock ticks. Bound
    // to ClockService rather than to a timer of its own: the panel already has
    // a once-a-second heartbeat, and a second one for an age in minutes would
    // be a timer per question.
    readonly property int age: root.fetchedAt === 0
        ? -1
        : Math.max(0, Math.floor(
            (ClockService.now.getTime() - root.fetchedAt) / 60000))

    // Past `weatherStaleMinutes` the reading stops being the weather and starts
    // being a number from earlier. Said out loud rather than hidden: a panel
    // that silently showed six-hour-old conditions is the one failure mode a
    // cached reading has.
    readonly property bool stale: root.age < 0
        || root.age > Config.weatherStaleMinutes

    // "just now", "12m ago", "3h ago". The sentence the page and the pill's
    // tooltip both use, so there is one of it.
    readonly property string ageWord: {
        if (root.age < 0)
            return "never";

        if (root.age < 1)
            return "just now";

        if (root.age < 60)
            return root.age + "m ago";

        const hours = Math.floor(root.age / 60);

        if (hours < 24)
            return hours + "h ago";

        return Math.floor(hours / 24) + "d ago";
    }

    // ---- units -------------------------------------------------------------
    //
    // The API is asked for the unit, rather than the numbers being converted
    // here: it has the conversion and a second copy of it here would be a
    // second place to get it wrong.
    readonly property string tempUnit: Config.weatherMetric ? "celsius" : "fahrenheit"
    readonly property string windUnit: Config.weatherMetric ? "kmh" : "mph"
    readonly property string degree: Config.weatherMetric ? "°C" : "°F"
    readonly property string speedWord: Config.weatherMetric ? "km/h" : "mph"

    // Rounded, and with the degree sign but no unit letter: a pill has room for
    // "27°" and the page says which scale once in its own line.
    function temp(value): string {
        if (value === null || value === undefined || isNaN(value))
            return "--°";

        return Math.round(value) + "°";
    }

    readonly property string reading: root.ready ? root.temp(root.current.temp) : "--°"

    // ---- what the codes mean ------------------------------------------------
    //
    // WMO 4677, which is what Open-Meteo reports. Collapsed to the glyph and
    // the word the panel actually draws — the standard distinguishes "slight"
    // from "moderate" drizzle, and a 24px glyph cannot.
    //
    // A function rather than a map, because the codes come in runs (51/53/55 is
    // drizzle getting heavier) and a table would be thirty rows of the same
    // three answers.
    function describe(code: int, day: bool): var {
        const night = day === false;

        if (code === 0)
            return { icon: night ? "moon" : "sun", word: "Clear" };

        if (code === 1)
            return { icon: night ? "moon" : "sun", word: "Mostly clear" };

        if (code === 2)
            return { icon: night ? "cloud-moon" : "cloud-sun", word: "Partly cloudy" };

        if (code === 3)
            return { icon: "cloud", word: "Overcast" };

        if (code === 45 || code === 48)
            return { icon: "cloud-fog", word: "Fog" };

        if (code >= 51 && code <= 57)
            return { icon: "cloud-drizzle", word: "Drizzle" };

        if (code >= 61 && code <= 65)
            return { icon: "cloud-rain", word: "Rain" };

        if (code === 66 || code === 67)
            return { icon: "cloud-drizzle", word: "Freezing rain" };

        if (code >= 71 && code <= 77)
            return { icon: "cloud-snow", word: "Snow" };

        if (code >= 80 && code <= 82)
            return { icon: "cloud-rain", word: "Showers" };

        if (code === 85 || code === 86)
            return { icon: "cloud-snow", word: "Snow showers" };

        if (code >= 95)
            return { icon: "cloud-lightning", word: "Thunderstorm" };

        // Not a code this standard defines. A glyph that says "no idea" beats
        // one that guesses sunshine.
        return { icon: "cloud-off", word: "Unknown" };
    }

    readonly property var condition: root.ready
        ? root.describe(root.current.code, root.current.day)
        : { icon: "cloud-off", word: "No reading" }

    readonly property string icon: root.condition.icon
    readonly property string word: root.condition.word

    // The place, the condition and the temperature in one line — what anything
    // naming the weather in a sentence wants. Deliberately *without* the age:
    // whoever shows this decides whether it needs qualifying, and the pill's
    // tooltip appends it unconditionally rather than having it appear only
    // sometimes.
    readonly property string summary: root.ready
        ? Config.weatherPlace + " · " + root.word + " " + root.reading
        : root.failed ? "Weather unavailable" : "Weather loading"

    // ---- fetching ------------------------------------------------------------
    //
    // One request for everything the page draws — current, hourly and daily —
    // because three narrower requests would be three round trips for one view,
    // and Open-Meteo charges nothing for breadth.
    //
    // `timezone=auto` so the daily buckets are the *place's* days rather than
    // UTC's, which is the difference between "tomorrow" and "tomorrow after
    // 01:00".
    readonly property string url: {
        const params = [
            "latitude=" + Config.weatherLatitude,
            "longitude=" + Config.weatherLongitude,
            "current=temperature_2m,apparent_temperature,relative_humidity_2m,"
                + "is_day,precipitation,weather_code,wind_speed_10m",
            "hourly=temperature_2m,weather_code,precipitation_probability,is_day",
            "daily=weather_code,temperature_2m_max,temperature_2m_min,"
                + "precipitation_probability_max",
            "temperature_unit=" + root.tempUnit,
            "wind_speed_unit=" + root.windUnit,
            "forecast_days=" + Math.max(Config.weatherForecastDays, 2),
            "timezone=auto"
        ];

        return "https://api.open-meteo.com/v1/forecast?" + params.join("&");
    }

    function refresh(): void {
        if (fetch.running)
            return;

        // `-f` so an HTTP error is a non-zero exit rather than an error page
        // parsed as a reading, `-s` to keep curl's progress meter out of the
        // shell's log, and a timeout because a hung fetch would otherwise leave
        // `loading` true for the rest of the session and block every later
        // refresh through the guard above.
        fetch.command = ["curl", "-sfL", "--max-time", "20", root.url];
        fetch.running = true;
    }

    // The reading, applied and written through. Split from the parse so the
    // cache load and a fresh fetch land by exactly one path — a second
    // assignment site is how two copies of a validator start to disagree.
    function apply(data: var, at: double, persist: bool): bool {
        if (!data || !data.current)
            return false;

        const c = data.current;

        const next = {
            temp: Number(c.temperature_2m),
            feels: Number(c.apparent_temperature),
            humidity: Number(c.relative_humidity_2m),
            wind: Number(c.wind_speed_10m),
            rain: Number(c.precipitation),
            code: Math.round(Number(c.weather_code)),
            // The API reports 1/0; a view wants a bool, and the night glyphs
            // are the only reason this field is asked for at all.
            day: Number(c.is_day) !== 0
        };

        if (isNaN(next.temp) || isNaN(next.code))
            return false;

        root.current = next;
        root.days = root.parseDays(data.daily);
        root.lastHourly = data.hourly ?? null;
        root.hours = root.parseHours(root.lastHourly);
        root.fetchedAt = at;
        root.failed = false;

        if (persist)
            root.save(data, at);

        return true;
    }

    // "2026-12-17T14:00" -> a Date in local time. `new Date(string)` would read
    // it as UTC on some engines and local on others, and the API deliberately
    // sends no zone because `timezone=auto` already put the times in the
    // place's own — so the fields are taken apart by hand rather than guessed
    // at.
    function parseStamp(text: string): var {
        const match = /^(\d{4})-(\d{2})-(\d{2})(?:T(\d{2}):(\d{2}))?/
            .exec(String(text ?? ""));

        if (match === null)
            return null;

        return new Date(Number(match[1]), Number(match[2]) - 1, Number(match[3]),
                        Number(match[4] ?? 0), Number(match[5] ?? 0));
    }

    function parseDays(daily: var): var {
        if (!daily || !daily.time)
            return [];

        const out = [];
        const limit = Math.min(daily.time.length, Config.weatherForecastDays);

        for (let i = 0; i < limit; i++) {
            const when = root.parseStamp(daily.time[i]);
            if (when === null)
                continue;

            out.push({
                key: daily.time[i],
                // "Today" for the first, then the weekday letter group. The
                // word is computed here rather than in the delegate because a
                // delegate that formatted dates would do it once per day per
                // redraw for an answer that changes once a day.
                label: i === 0 ? "Today" : Qt.formatDate(when, "ddd"),
                code: Math.round(Number(daily.weather_code[i])),
                high: Number(daily.temperature_2m_max[i]),
                low: Number(daily.temperature_2m_min[i]),
                rain: Math.round(Number(daily.precipitation_probability_max[i] ?? 0))
            });
        }

        return out;
    }

    // The next few hours, which means *skipping the ones already gone*: the
    // hourly array starts at midnight local, so taking the first six of it
    // would show this morning's weather all afternoon. Found by timestamp
    // rather than by index arithmetic on "now", because a fetch at 13:59 and
    // one at 14:01 must not disagree about which hour is next.
    function parseHours(hourly: var): var {
        if (!hourly || !hourly.time)
            return [];

        const now = Date.now();
        const out = [];

        for (let i = 0; i < hourly.time.length; i++) {
            if (out.length >= Config.weatherForecastHours)
                break;

            const when = root.parseStamp(hourly.time[i]);
            if (when === null || when.getTime() < now)
                continue;

            out.push({
                key: hourly.time[i],
                label: Qt.formatDateTime(when, "HH:mm"),
                code: Math.round(Number(hourly.weather_code[i])),
                temp: Number(hourly.temperature_2m[i]),
                rain: Math.round(Number(hourly.precipitation_probability[i] ?? 0)),
                // Asked for per hour rather than assumed, so 20:00 gets a moon
                // and not a sun. The daily row has no equivalent and does not
                // want one: a whole day is a day.
                day: hourly.is_day === undefined
                    || Number(hourly.is_day[i]) !== 0
            });
        }

        return out;
    }

    Process {
        id: fetch

        stdout: StdioCollector {
            onStreamFinished: {
                const text = String(this.text).trim();

                if (text === "") {
                    root.failed = true;
                    return;
                }

                try {
                    if (!root.apply(JSON.parse(text), Date.now(), true))
                        root.failed = true;
                } catch (error) {
                    // A reading already in hand is kept. The log line is worth
                    // having once — a response that is not JSON means the URL
                    // or the API changed, which is not something the panel can
                    // recover from by trying again in fifteen minutes.
                    console.warn("WeatherService: response is not JSON (" + error + ")");
                    root.failed = true;
                }
            }
        }

        // A non-zero exit is the ordinary offline case (curl -f on an HTTP
        // error, or no route at all), so it sets the flag and says nothing:
        // a laptop that closed its lid on a train would otherwise fill the log.
        onExited: code => {
            if (code !== 0)
                root.failed = true;
        }
    }

    // ---- the cache -----------------------------------------------------------
    //
    // The *response*, verbatim, beside the moment it was taken — not the parsed
    // reading. Two reasons: `apply()` is then the only thing that has ever
    // turned a response into a reading, whether it came from the network or
    // from here, and a parser that changes shape keeps working on an old file
    // rather than reading fields that are no longer written.
    function save(data: var, at: double): void {
        file.setText(JSON.stringify({ fetchedAt: at, data: data }));
    }

    function load(): void {
        const text = file.text();

        if (!text || text.trim() === "")
            return;

        try {
            const cached = JSON.parse(text);
            const at = Number(cached.fetchedAt);

            if (isNaN(at) || at <= 0)
                return;

            // The hourly strip is rebuilt against *now*, so a cache from this
            // morning comes back with this afternoon's hours and not with the
            // ones it was written holding. `persist: false` — writing the same
            // bytes back out on startup would be a disk write per launch.
            root.apply(cached.data, at, false);
        } catch (error) {
            console.warn("WeatherService: " + Config.weatherStatePath
                + " is not valid JSON, ignoring (" + error + ")");
        }
    }

    Component.onCompleted: {
        Quickshell.execDetached(["mkdir", "-p", Config.cosmosStateDir]);
        root.load();
        root.refresh();
    }

    Connections {
        target: file

        function onLoaded() { root.load(); }
    }

    FileView {
        id: file

        path: Config.weatherStatePath

        // Read synchronously on the first `text()`, so the pill has a
        // temperature on the frame the shell draws rather than one fetch later
        blockLoading: true
        atomicWrites: true
        watchChanges: false

        // A first run has no cache. That is the ordinary case.
        printErrors: false
    }

    Timer {
        // Open-Meteo updates current conditions about every fifteen minutes, so
        // polling faster asks the same question twice. `triggeredOnStart` is
        // deliberately off: Component.onCompleted already did the first fetch,
        // and a second one a frame later would be the same request.
        interval: Math.max(1, Config.weatherRefreshMinutes) * 60000
        running: true
        repeat: true
        onTriggered: root.refresh()
    }

    // The hourly block of the response in hand, kept so the hour tick below has
    // something to re-cut. Held rather than read back out of the cache file,
    // which would be a disk read per hour.
    property var lastHourly: null

    // The hourly strip is relative to now, so it has to be re-cut as the hours
    // pass rather than only when a fetch lands — otherwise a panel left open
    // over lunch keeps offering 11:00 as the next hour. One pass over at most
    // sixteen rows, once an hour; `hourKey` is a string for the same reason
    // `todayKey` is, so this fires on the hour and not every tick.
    Connections {
        target: ClockService

        function onHourKeyChanged() {
            if (root.lastHourly !== null)
                root.hours = root.parseHours(root.lastHourly);
        }
    }

    IpcHandler {
        target: "weather"

        // quickshell ipc call weather refresh
        function refresh(): void { root.refresh(); }

        function state(): string {
            return JSON.stringify({
                place: Config.weatherPlace,
                ready: root.ready,
                loading: root.loading,
                failed: root.failed,
                stale: root.stale,
                age: root.age,
                ageWord: root.ageWord,
                fetchedAt: root.fetchedAt,
                current: root.current,
                condition: root.condition,
                days: root.days,
                hours: root.hours,
                url: root.url
            });
        }
    }
}
