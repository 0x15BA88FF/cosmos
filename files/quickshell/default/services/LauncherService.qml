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
            ready: true
        },
        {
            id: "calculator",
            name: "Calculator",
            prefix: "=",
            icon: "calculator",
            accent: Config.greenColor,
            hint: "Evaluate an expression",
            ready: true
        },
        {
            id: "emoji",
            name: "Emoji",
            prefix: ":",
            icon: "smile",
            accent: Config.pinkColor,
            hint: "Search emoji",
            ready: true
        },
        {
            id: "shell",
            name: "Shell",
            prefix: "$",
            icon: "terminal",
            accent: Config.tealColor,
            hint: "Run a command",
            ready: true
        },
        {
            id: "windows",
            name: "Windows",
            prefix: "@",
            icon: "app-window-mac",
            accent: Config.purpleColor,
            hint: "Switch to a window",
            ready: true
        },
        {
            id: "clipboard",
            name: "Clipboard",
            // ";" because it is unshifted and sits next to ":" — the two modes
            // that put text somewhere are neighbours under the same finger
            prefix: ";",
            icon: "clipboard",
            accent: Config.orangeColor,
            hint: "Paste from history",
            ready: true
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

    // Where "back" goes. Every mode change pushes the mode it left, so back
    // retraces exactly the route taken in — including Tab, which is a mode
    // change like any other. Emptied when the launcher opens, so a trail
    // never outlives the session that made it.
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
        if (root.mode === "actions")
            return root.matchActions(root.query);
        if (root.mode === "calculator")
            return root.matchCalculator(root.query);
        if (root.mode === "emoji")
            return root.matchEmoji(root.query);
        if (root.mode === "shell")
            return root.matchShell(root.query);
        if (root.mode === "windows")
            return root.matchWindows(root.query);
        if (root.mode === "clipboard")
            return root.matchClipboard(root.query);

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

    // What to say instead of "no matches" when a mode's list is empty for a
    // reason of its own. "" means the ordinary wording is right.
    //
    // Three different nothings, and conflating them is how an empty list reads
    // as broken: a mode waiting for input, a mode with nothing to offer, and a
    // mode whose data is not installed.
    readonly property string emptyReason: {
        // Only ever speaks about an empty list. Without this gate the property
        // cheerfully reported "Clipboard history is empty" next to 24 rows —
        // harmless on screen, because the view only shows it when the list is
        // actually empty, but a property that lies is a trap for the next
        // reader and it is exposed over IPC for debugging.
        if (root.count > 0)
            return "";

        if (root.mode === "emoji" && EmojiService.unavailable)
            return "Emoji data missing — rebuild to install it";
        if (root.mode === "clipboard" && ClipboardService.unavailable)
            return "Clipboard history unavailable — is clipcatd running?";

        // Waiting for input, rather than having found nothing
        if (root.query === "") {
            if (root.mode === "calculator")
                return "Type an expression";
            if (root.mode === "shell")
                return "Type a command";
            if (root.mode === "windows")
                return "No other windows open";
            if (root.mode === "clipboard")
                return "Clipboard history is empty";
        }

        return "";
    }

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

    // Everything in the action catalogue, searchable. This mode was declared
    // in the registry above long before it could do anything — it is the
    // second consumer that made a catalogue worth having, rather than thirty
    // buttons written out in the island's actions view.
    //
    // The island presents the same actions as a tree because that is how a row
    // of 24px circles has to present them; typing wants them flat, so the
    // group each one came from becomes part of the row's subtitle instead of
    // part of its position. Neither view owns the actions.
    function matchActions(query) {
        return ActionsService.match(query).map(action => ({
            kind: "action",
            id: action.actionId,
            label: action.label,

            // The group, the hint, and whether it can run at all. The "not
            // available" suffix is the same wording the base view uses for a
            // mode that is not built yet, for the same reason: an action that
            // is listed and does nothing when activated is worse than one that
            // says so before being picked.
            sublabel: [
                action.group,
                action.hint,
                action.ready ? "" : "not available"
            ].filter(part => part !== "").join(" · "),

            icon: action.icon,
            badge: ""
        }));
    }

    // One row: the result, or what is wrong with the expression. The row is
    // the answer rather than a list of candidates, so the calculator reads as
    // a readout with the result sitting where the first result always sits.
    function matchCalculator(query) {
        if (String(query).trim() === "")
            return [];

        const outcome = CalculatorService.evaluate(query);

        if (!outcome.ok) {
            // A half-typed expression is the normal case, not a failure worth
            // an error row — "2+" is on the way to "2+2"
            if (outcome.error === "")
                return [];

            return [{
                kind: "note",
                id: "calc-error",
                label: outcome.error,
                sublabel: query,
                icon: "calculator",
                badge: ""
            }];
        }

        return [{
            kind: "calc",
            id: "calc",
            label: outcome.text,
            sublabel: query + "  ·  Enter copies",
            icon: "calculator",
            badge: "",
            value: outcome.text
        }];
    }

    function matchEmoji(query) {
        return EmojiService.search(query, Config.launcherMaxRows * 3)
            .map(entry => ({
                kind: "emoji",
                id: entry.emoji,
                label: entry.name,
                sublabel: entry.keywords,
                icon: "",
                badge: "",
                emoji: entry.emoji
            }));
    }

    // The literal command first, then PATH completions. The typed line always
    // comes first and always runs exactly as written: in a shell box the thing
    // you typed is the thing you meant, and a completion list that could
    // reorder under you between reading and pressing Enter would be a way to
    // run the wrong command.
    function matchShell(query) {
        const line = String(query).trim();
        if (line === "")
            return [];

        const out = [{
            kind: "command",
            id: "run",
            label: line,
            sublabel: "Run  ·  Shift+Enter in " + Config.terminal,
            icon: "terminal",
            badge: "",
            command: line
        }];

        // Completions for a bare word only. Once there is a space the line is
        // a command with arguments, and completing the whole thing against
        // executable names would be nonsense.
        if (line.indexOf(" ") < 0) {
            const names = CommandService.search(line, Config.launcherMaxRows);

            for (let i = 0; i < names.length; i++) {
                if (names[i] === line)
                    continue;

                out.push({
                    kind: "command",
                    id: "exec:" + names[i],
                    label: names[i],
                    sublabel: "on $PATH",
                    icon: "terminal",
                    badge: "",
                    command: names[i]
                });
            }
        }

        return out;
    }

    function matchWindows(query) {
        return WindowsService.search(query, Config.launcherMaxRows * 3)
            .map(window => ({
                kind: "window",
                id: window.address,
                label: window.title !== "" ? window.title : window.appClass,
                sublabel: window.workspace !== ""
                    ? window.appClass + "  ·  workspace " + window.workspace
                    : window.appClass,
                icon: "app-window-mac",
                badge: "",
                address: window.address,
                appClass: window.appClass
            }));
    }

    function matchClipboard(query) {
        return ClipboardService.search(query, Config.launcherMaxRows * 3)
            .map(clip => ({
                kind: "clip",
                id: clip.id,
                label: clip.preview,
                // No sublabel: a clipboard preview is the content, and it
                // wants the whole row's width before it elides
                sublabel: "",
                icon: "clipboard",
                badge: "",
                clipId: clip.id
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
        root.prepareMode(id);
    }

    // Modes backed by something outside this service fetch it on entry.
    //
    // Called from here *and* from reset(), because a launcher opened straight
    // into a mode (Super+Space, `launcher mode emoji`) never passes through
    // applyMode. Deliberately not done from inside the `results` binding,
    // where a load would be a side effect of evaluating a property.
    //
    // All three are idempotent and cheap after the first call: the emoji data
    // and the PATH scan are cached for the session, and refreshing Hyprland's
    // toplevels is what keeps the window list honest between opens.
    function prepareMode(id) {
        if (id === "emoji")
            EmojiService.load();
        else if (id === "shell")
            CommandService.load();
        else if (id === "windows")
            WindowsService.refresh();
        else if (id === "clipboard")
            ClipboardService.refresh();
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
    // Only IslandService.back() calls this. The launcher's levels are the
    // innermost rung of the island's one back stack rather than a private
    // stack with its own keys, so Backspace and the backdrop reach them
    // through the same path everything else uses.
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

    // Enter, or a click on a row.
    //
    // Entering a mode is navigation and keeps the launcher open. Everything
    // else is a terminal action: it finishes the launcher, which dismisses the
    // island outright rather than backing out a level (see
    // IslandService.finishLauncher). Closing first means the island is already
    // collapsing while the thing starts, rather than sitting open over it.
    function activate(index) {
        const item = root.results[index ?? root.selectedIndex];
        if (!item)
            return;

        switch (item.kind) {
        case "mode":
            root.enterMode(item.id, "");
            return;

        case "app":
            IslandService.finishLauncher();
            item.entry.execute();
            return;

        case "calc":
            ClipboardService.copy(item.value);
            IslandService.finishLauncher();
            return;

        case "emoji":
            EmojiService.copy(item.emoji);
            IslandService.finishLauncher();
            return;

        case "command":
            IslandService.finishLauncher();
            CommandService.run(item.command);
            return;

        // An action from the catalogue. Closing first, like every other
        // terminal row: several actions put something else on screen — the
        // region picker, the colour picker, hyprlock — and the launcher must
        // not still be sitting over them.
        //
        // `run` declines an action that is not ready rather than doing half of
        // it, so a row listed as unavailable closes nothing and changes
        // nothing.
        case "action":
            if (!ActionsService.run(item.id))
                return;

            IslandService.finishLauncher();
            return;

        case "window":
            IslandService.finishLauncher();
            WindowsService.focus(item.address);
            return;

        case "clip":
            // Promoted rather than copied: clipcat already holds the content,
            // so making it current keeps whatever it is — including the bits
            // that would not survive a round trip through a string here
            ClipboardService.promote(item.clipId);
            IslandService.finishLauncher();
            return;

        // A readout rather than an action — a calculator error, for instance.
        // Activating it does nothing, deliberately: closing the launcher
        // because Enter was pressed on an error message would lose the
        // expression being corrected.
        case "note":
            return;
        }
    }

    // Shift+Enter, or a right click. Only shell mode has a second thing to do
    // with a row — run it in a terminal instead of detached — so everywhere
    // else this is the primary action, which keeps the key from feeling dead.
    function activateSecondary(index) {
        const item = root.results[index ?? root.selectedIndex];
        if (!item)
            return;

        if (item.kind === "command") {
            IslandService.finishLauncher();
            CommandService.runInTerminal(item.command);
            return;
        }

        root.activate(index);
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
        root.prepareMode(root.mode);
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
