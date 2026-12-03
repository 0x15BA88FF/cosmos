pragma Singleton

import Quickshell
import QtQuick

import "../config"

// The omni launcher's own state: which mode it is in, what has been typed,
// which row is selected, and what those three add up to as a result list.
//
// Whether the launcher is *on screen* is deliberately not here — that is
// `IslandService.launcherOpen`, alongside `statusOpen` and `mediaExpanded`,
// because it is the island that decides which surface owns the pill. This owns
// only what lives inside the launcher, so the view can stay a renderer (the
// WorkspacesView/WorkspacesService split, per the agent guide's conventions).
Singleton {
    id: root

    // ---- the mode registry ---------------------------------------------
    //
    // One entry per mode, and the single place a mode is described. Adding a
    // mode is adding a row here plus the code that answers `results` for it;
    // nothing else in the launcher names modes individually.
    //
    //  - `prefix` is the character that enters the mode by being typed as the
    //    first character of the field. Apps has one ("/") *and* is the default
    //    mode, so it is reachable both ways: with no prefix at all, and
    //    explicitly from inside another mode.
    //  - `accent` tints the mode badge and the selected row, so each mode
    //    reads as its own thing without a second layout.
    //  - `ready` is false for the modes that exist in the registry but have no
    //    implementation yet. They are reachable, show their badge, and say so
    //    rather than looking broken or silently doing nothing.
    readonly property var modes: [
        {
            id: "apps",
            name: "Apps",
            prefix: "/",
            icon: "layout-grid",
            accent: Config.blueColor,
            hint: "Launch an application",
            ready: true
        },
        {
            id: "actions",
            name: "Actions",
            prefix: ">",
            icon: "zap",
            accent: Config.amberColor,
            hint: "Run a shell action",
            ready: false
        },
        {
            id: "calculator",
            name: "Calculator",
            prefix: "=",
            icon: "calculator",
            accent: Config.greenColor,
            hint: "Evaluate an expression",
            ready: false
        },
        {
            id: "emoji",
            name: "Emoji",
            prefix: ":",
            icon: "smile",
            accent: Config.pinkColor,
            hint: "Search emoji",
            ready: false
        },
        {
            id: "shell",
            name: "Shell",
            prefix: "$",
            icon: "terminal",
            accent: Config.tealColor,
            hint: "Run a command",
            ready: false
        },
        {
            id: "windows",
            name: "Windows",
            prefix: "@",
            icon: "app-window-mac",
            accent: Config.purpleColor,
            hint: "Switch to a window",
            ready: false
        }
    ]

    // The base view: the mode list itself. Not a mode — it is the launcher
    // with no mode chosen, which is why it has no registry entry and no
    // prefix, and why `activeMode` is null while it is showing.
    readonly property string baseMode: "base"

    // Which mode the launcher is in; `baseMode` lists the modes themselves.
    property string mode: root.baseMode

    // What has been typed, minus any prefix that was consumed to enter a mode.
    // Owned here rather than read off the text field so that stripping a
    // prefix, clearing on a mode change and resetting on open are all the same
    // operation — a write to this — instead of three reaching into the view.
    property string query: ""

    property int selectedIndex: 0

    // Where "back" goes. Every mode change pushes the mode it left, so Escape
    // and Backspace retrace exactly the route taken in — including Tab, which
    // is a mode change like any other. Emptied when the launcher opens, so a
    // trail never outlives the session that made it.
    //
    // Bounded: entering a mode already on top is not pushed again, and the
    // trail is capped, so bouncing between two modes cannot grow it forever.
    property var modeStack: []

    readonly property int maxModeStack: 16

    // Which row was selected in each mode, so moving between modes and coming
    // back does not throw the selection away. Keyed by mode id, and cleared on
    // open — within one session the launcher remembers where you were; a fresh
    // open starts at the top.
    property var selectionMemory: ({})

    // First row of the visible window. The launcher shows at most
    // Config.launcherMaxRows rows and scrolls this window over the results
    // instead of growing — which is also what makes measuring the rows
    // affordable, since only the window is ever instantiated.
    property int windowStart: 0

    readonly property var activeMode: root.modeById(root.mode)

    // Tab order for mode cycling: the base view, then the registry in order,
    // so Tab from the last mode lands back on the mode list rather than
    // skipping it.
    readonly property var cycleOrder:
        [root.baseMode].concat(root.modes.map(m => m.id))

    // Rows the launcher is currently showing, as uniform objects so one
    // delegate renders both the mode list and a mode's own results:
    //
    //   { kind, id, label, sublabel, icon, badge, entry? }
    //
    // `kind` is what activating the row does — "mode" enters it, "app"
    // launches it. No accent: rows are monochrome, and a mode's accent is read
    // from `activeMode` by the one thing that wears it, the indicator circle.
    readonly property var results: {
        if (root.mode === root.baseMode)
            return root.matchModes(root.query);
        if (root.mode === "apps")
            return root.matchApps(root.query);

        // A registered mode with no implementation yet. Empty, and the view
        // says why — see LauncherView's empty state.
        return [];
    }

    readonly property int count: root.results.length

    // The rows actually on screen: the window, clamped to what exists
    readonly property var visibleResults:
        root.results.slice(root.windowStart, root.windowStart + Config.launcherMaxRows)

    readonly property bool scrollable: root.count > Config.launcherMaxRows

    // Whether the current mode can produce results at all. The view needs to
    // tell "nothing matched what you typed" apart from "this mode is not
    // built yet", which are the same empty list.
    readonly property bool modeReady: root.mode === root.baseMode
        || (root.activeMode !== null && root.activeMode.ready === true)

    function modeById(id) {
        for (let i = 0; i < root.modes.length; i++) {
            if (root.modes[i].id === id)
                return root.modes[i];
        }
        return null;
    }

    // The mode a typed character enters, or null if the character is not a
    // registered prefix. The empty-prefix guard matters: without it a mode that
    // declared no prefix would match every character typed.
    function modeForPrefix(character) {
        if (character === "")
            return null;

        for (let i = 0; i < root.modes.length; i++) {
            const mode = root.modes[i];
            if (mode.prefix !== "" && mode.prefix === character)
                return mode;
        }
        return null;
    }

    // ---- result building ------------------------------------------------

    function matchModes(query) {
        const needle = query.toLowerCase();

        return root.modes
            .filter(mode => needle === ""
                || mode.name.toLowerCase().includes(needle)
                || mode.id.includes(needle))
            .map(mode => ({
                kind: "mode",
                id: mode.id,
                label: mode.name,
                // The prefix doubles as the row's trailing hint, so the base
                // view teaches the prefixes just by being looked at
                sublabel: mode.ready ? mode.hint : mode.hint + " · not available yet",
                icon: mode.icon,
                badge: mode.prefix
            }));
    }

    function matchApps(query) {
        const needle = query.toLowerCase();

        const entries = DesktopEntries.applications.values
            .filter(entry => !(entry.noDisplay ?? false))
            .filter(entry => needle === ""
                || entry.name.toLowerCase().includes(needle)
                || String(entry.id ?? "").toLowerCase().includes(needle)
                || String(entry.genericName ?? "").toLowerCase().includes(needle));

        // Prefix matches first, then alphabetical within each group: typing
        // "fi" should reach Firefox before "Nautilus Files". Beyond that the
        // order is stable and boring on purpose — there is no usage history
        // or frecency here, so the same query always gives the same list.
        entries.sort((a, b) => {
            if (needle !== "") {
                const aPrefix = a.name.toLowerCase().startsWith(needle) ? 0 : 1;
                const bPrefix = b.name.toLowerCase().startsWith(needle) ? 0 : 1;
                if (aPrefix !== bPrefix)
                    return aPrefix - bPrefix;
            }
            return a.name.localeCompare(b.name);
        });

        return entries.map(entry => ({
            kind: "app",
            id: entry.id ?? entry.name,
            label: entry.name,
            sublabel: String(entry.genericName ?? entry.comment ?? ""),
            icon: "",
            badge: "",
            entry: entry
        }));
    }

    // ---- editing --------------------------------------------------------

    // Everything typed into the field arrives here, which is what makes the
    // prefixes work from both the base view and Apps mode without the view
    // knowing a prefix exists.
    //
    // Only the *first* character of the field is tested, so a prefix character
    // typed mid-query ("c++" in Apps) is just text. Prefixes are live from the
    // base view and Apps only: inside another mode the characters belong to
    // that mode's query, or you could never type "=" into the calculator.
    function setQuery(text) {
        if (root.mode === root.baseMode || root.mode === "apps") {
            const mode = root.modeForPrefix(text.charAt(0));
            if (mode !== null) {
                root.enterMode(mode.id, text.slice(1));
                return;
            }
        }

        root.query = text;
        root.selectedIndex = 0;
        root.windowStart = 0;
    }

    // Switch mode without touching the back trail. Restores that mode's
    // remembered row: the index may be past the end of the incoming result
    // list, which onResultsChanged clamps once the list settles.
    function applyMode(id, query) {
        root.mode = id;
        root.query = query ?? "";
        root.windowStart = 0;
        root.selectedIndex = root.recallSelection(id);
        root.ensureVisible();
    }

    // Enter a mode, remembering where we came from so back can retrace it.
    function enterMode(id, query) {
        if (id === root.mode) {
            // Re-entering the mode you are in is a reset of its query, not a
            // step deeper — pushing here is what would let "/" typed twice in
            // Apps build a trail of Apps entries.
            root.query = query ?? "";
            root.selectedIndex = 0;
            root.windowStart = 0;
            return;
        }

        root.rememberSelection();

        const stack = root.modeStack.slice();
        stack.push(root.mode);
        root.modeStack = stack.length > root.maxModeStack
            ? stack.slice(stack.length - root.maxModeStack) : stack;

        root.applyMode(id, query);
    }

    // One level back inside the launcher: to the mode this one was entered
    // from. Returns false when there is no trail left, so the caller decides
    // what "back" means above the launcher — handing the pill back to the
    // island, or closing it.
    //
    // Both Escape and Backspace-on-empty come through here, deliberately: two
    // keys that both mean "back" must not disagree about where back is.
    function goBack() {
        if (root.modeStack.length === 0)
            return false;

        root.rememberSelection();

        const stack = root.modeStack.slice();
        const to = stack.pop();
        root.modeStack = stack;

        root.applyMode(to, "");
        return true;
    }

    // Tab / Shift+Tab. A mode change like any other, so it joins the trail —
    // back then retraces the tabbing rather than jumping somewhere the user
    // never was. Carries no query across: the text belongs to the mode it was
    // typed in, and keeping it would run a stale Apps query against the
    // calculator.
    function cycleMode(delta) {
        const order = root.cycleOrder;
        const at = order.indexOf(root.mode);
        const next = ((at + delta) % order.length + order.length) % order.length;
        root.enterMode(order[next], "");
    }

    function rememberSelection() {
        const memory = root.selectionMemory;
        memory[root.mode] = root.selectedIndex;
        root.selectionMemory = memory;
    }

    function recallSelection(id) {
        const at = root.selectionMemory[id];
        return (at !== undefined && at >= 0) ? at : 0;
    }

    function moveSelection(delta) {
        if (root.count === 0) {
            root.selectedIndex = 0;
            root.windowStart = 0;
            return;
        }

        // Wraps, like the island's own keyboard ring
        root.selectedIndex =
            ((root.selectedIndex + delta) % root.count + root.count) % root.count;
        root.ensureVisible();
    }

    function select(index) {
        if (index >= 0 && index < root.count) {
            root.selectedIndex = index;
            root.ensureVisible();
        }
    }

    // Scroll the window the least amount that puts the selection inside it,
    // then keep it in range. Wrapping from the last row to the first lands
    // outside the window in one step, which this turns into a jump to the top
    // rather than a scroll through everything in between.
    function ensureVisible() {
        const rows = Config.launcherMaxRows;

        if (root.selectedIndex < root.windowStart)
            root.windowStart = root.selectedIndex;
        else if (root.selectedIndex >= root.windowStart + rows)
            root.windowStart = root.selectedIndex - rows + 1;

        root.windowStart =
            Math.max(0, Math.min(root.windowStart, root.count - rows));
    }

    // Enter, or a click on a row: enter the mode, or launch the app.
    function activate(index) {
        const item = root.results[index ?? root.selectedIndex];
        if (!item)
            return;

        if (item.kind === "mode") {
            root.enterMode(item.id, "");
            return;
        }

        if (item.kind === "app") {
            // Dismiss the island outright, not back a level: launching is the
            // end of the interaction. Every mode's terminal action should use
            // finishLauncher() for the same reason — entering a mode is
            // navigation, acting on a row is not.
            //
            // Closed first, so the island is already collapsing while the app
            // starts rather than sitting open over it.
            IslandService.finishLauncher();
            item.entry.execute();
        }
    }

    // Called by IslandService when the launcher opens, so every open starts
    // from a known state.
    function reset(modeId) {
        // A fresh open starts with no trail and no remembered rows. The
        // memory is for moving around *within* one session; carrying it across
        // opens would have the launcher come up on whatever was selected
        // yesterday.
        root.modeStack = [];
        root.selectionMemory = {};

        root.mode = modeId !== undefined && modeId !== "" ? modeId : root.baseMode;
        root.query = "";
        root.selectedIndex = 0;
        root.windowStart = 0;
    }

    // The result list changes under the selection whenever the query does;
    // keep the selection inside it rather than letting Enter fire on a row
    // that is no longer there.
    onResultsChanged: {
        if (root.selectedIndex >= root.count)
            root.selectedIndex = Math.max(0, root.count - 1);

        root.ensureVisible();
    }
}
