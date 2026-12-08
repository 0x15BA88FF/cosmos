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
    //    first character of the field. Apps has one (Space) *and* is the
    //    default mode, so it is reachable both ways: with no prefix at all, and
    //    explicitly from inside another mode.
    //  - `badge` overrides what the mode row prints for its prefix, for the
    //    one prefix that would otherwise be invisible (Apps's space).
    //  - `accent` tints the mode badge and the selected row, so each mode
    //    reads as its own thing without a second layout.
    //  - `ready` is false for the modes that exist in the registry but have no
    //    implementation yet. They are reachable, show their badge, and say so
    //    rather than looking broken or silently doing nothing.
    readonly property var modes: [
        {
            id: "apps",
            name: "Apps",
            prefix: " ",
            badge: "␣",
            icon: "layout-grid",
            accent: Config.blueColor,
            hint: "Launch an application",
            ready: true
        },
        {
            id: "actions",
            name: "Actions",
            // "/" because Apps no longer uses it, and it is unshifted
            prefix: "/",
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
            // "." rather than ":" — unshifted, so picking an emoji costs one
            // key instead of two
            prefix: ".",
            icon: "smile",
            accent: Config.pinkColor,
            hint: "Search emoji",
            ready: true
        },
        {
            id: "shell",
            name: "Shell",
            // "\\" rather than "$" — unshifted, so Super+<prefix> does not
            // collide with the Super+Shift+<n> workspace binds
            prefix: "\\",
            icon: "terminal",
            accent: Config.tealColor,
            hint: "Run a command",
            ready: true
        },
        {
            id: "windows",
            name: "Windows",
            // "]" rather than "@" — unshifted, so Super+<prefix> does not
            // collide with the Super+Shift+<n> workspace binds
            prefix: "]",
            icon: "app-window-mac",
            accent: Config.purpleColor,
            hint: "Switch to a window",
            ready: true
        },
        {
            id: "clipboard",
            name: "Clipboard",
            // ";" because it is unshifted and sits beside "." under the same
            // hand — the two modes that put text somewhere are neighbours
            prefix: ";",
            icon: "clipboard",
            accent: Config.orangeColor,
            hint: "Paste from history",
            ready: true
        },
        {
            id: "theme",
            name: "Theme",
            // "'" because it is unshifted and the obvious letters are taken:
            // "t" is not a prefix (the modes are punctuation, so typing a word
            // stays a search), and ";" "," "." are the three grid-ish modes.
            prefix: "'",
            icon: "palette",
            accent: Config.purpleColor,
            hint: "Change the colour scheme",
            ready: true
        },
        {
            id: "wallpaper",
            name: "Wallpaper",
            // "," because it is unshifted and sits beside "." and ";", with
            // the other two modes that are a grid of pictures rather than a
            // list of words
            prefix: ",",
            icon: "image",
            accent: Config.tealColor,
            hint: "Change the wallpaper",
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

    // Set when the wallpaper mode is entered, cleared the moment its rows
    // exist and the selection has been put on the wallpaper in use.
    //
    // A one-shot rather than a binding, because the thing it needs may not be
    // there yet: entering the mode for the first time in a session starts a
    // directory scan, so `currentIndex` is -1 for a frame or two. And it has
    // to be consumed rather than re-applied, or arrowing away from the current
    // wallpaper would snap straight back to it.
    property bool pendingCurrent: false

    // ---- the shape of the result list -----------------------------------
    //
    // Most modes are a list: one result per row, `launcherMaxRows` of them on
    // screen. Two are grids — emoji and wallpaper — because in both the result
    // *is* its own label: a name and a keyword line beside an emoji is three
    // lines of text to read before you recognise the thing you were already
    // looking at, and nobody recognises a wallpaper by its filename.
    //
    // The difference is expressed as a column count and an aspect, and nothing
    // else. The results stay one flat list, the window stays a slice of it,
    // and the selection stays an index into it — so a grid is a layout the
    // view chooses, not a second kind of result with its own navigation and
    // its own bugs. Only `pageSize`, `fetchLimit` and the step Up/Down takes
    // change with it.
    readonly property int columns:
        root.mode === "emoji" ? Config.launcherEmojiColumns
        : root.mode === "wallpaper" ? Config.launcherWallpaperColumns
        : 1

    // A cell's width over its height. Square for emoji, because a glyph is;
    // 16:9 for wallpapers, because that is the shape of the thing being chosen
    // and a square thumbnail of a wide picture is a crop of it.
    readonly property real cellAspect:
        root.mode === "wallpaper" ? Config.launcherWallpaperAspect : 1

    readonly property int visibleLines:
        root.mode === "emoji" ? Config.launcherEmojiRows
        : root.mode === "wallpaper" ? Config.launcherWallpaperRows
        : Config.launcherMaxRows

    // How many results are on screen at once
    readonly property int pageSize: root.columns * root.visibleLines

    // Whether the selected result's name is worth printing beside the count.
    // True only for emoji: nineteen hundred faces look alike at 26px and the
    // grid has no room to caption them. A wallpaper is recognised by looking
    // at it, so its filename would be noise.
    readonly property bool namesSelection: root.mode === "emoji"

    // How many results a mode is asked for: a few screens' worth, so there is
    // something to scroll into without every mode listing everything it knows
    // on every keystroke. Derived from the page rather than fixed, because the
    // grid's page is six times the list's and a flat cap tuned for eight rows
    // left it a third full.
    //
    // Emoji is the exception: 0 means "all of them". Its whole point is
    // browsing, and a cap here was the reason the grid stopped after a few
    // pages — the rest of Unicode was loaded and unreachable. The launcher
    // still only creates the visible window, so the full result array is a
    // list of objects and not a list of delegates.
    readonly property int fetchLimit:
        root.mode === "emoji" ? 0 : root.pageSize * 3

    // First result of the visible window. The launcher shows `pageSize`
    // results and scrolls this window over the rest instead of growing —
    // which is also what keeps the cost flat, since only the window is ever
    // instantiated.
    //
    // In a grid it is kept on a column boundary, or scrolling would shuffle
    // which column each emoji sits in and the whole thing would appear to
    // shear sideways by one.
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
    //   { kind, id, label, sublabel, icon, badge,
    //     image?, secondaryIcon?, secondaryDestroys?, entry?, … }
    //
    // `kind` is what activating the row does — "mode" enters it, "app"
    // launches it. No accent: rows are monochrome, and a mode's accent is read
    // from `activeMode` by the one thing that wears it, the indicator circle.
    //
    // The optional fields are what a row needs beyond a glyph and two lines.
    // `image` puts a picture in the icon slot instead of the glyph, which only
    // clipboard image clips do. `secondaryIcon` is the row's own button for its
    // second action and names the glyph on it; `secondaryDestroys` reddens that
    // button's hover, because a button that throws something away should not
    // look like one that does not. Past that, each `kind` carries whatever its
    // own action needs — an `entry` to launch, an `address` to focus, a `fill`
    // to put back in the field — and only its branch of `activate` reads it.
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
        if (root.mode === "wallpaper")
            return root.matchWallpaper(root.query);
        if (root.mode === "theme")
            return root.matchTheme(root.query);

        // A registered mode with no implementation yet. Empty, and the view
        // says why — see LauncherView's empty state.
        return [];
    }

    readonly property int count: root.results.length

    // The results actually on screen: the window, clamped to what exists
    readonly property var visibleResults:
        root.results.slice(root.windowStart, root.windowStart + root.pageSize)

    readonly property bool scrollable: root.count > root.pageSize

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
        if (root.mode === "wallpaper" && WallpaperService.entries.length === 0)
            return "No images in " + Config.wallpaperDirectory;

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
                // view teaches the prefixes just by being looked at. A mode
                // can override the glyph when the prefix is invisible (Space).
                sublabel: mode.ready ? mode.hint : mode.hint + " · not available yet",
                icon: mode.icon,
                badge: mode.badge ?? mode.prefix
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
    // Past lines for a mode, as rows that put themselves back in the field.
    //
    // Deliberately *not* activated like the row they came from: a past
    // expression is a starting point and not an answer, and a command you ran
    // before usually wants one argument changed. So activating one loads it
    // for editing and the mode's own Enter then does what it always does —
    // copy the result, run the line. The history adds a way *into* a mode
    // without adding a second way to act in it.
    //
    // The line matching what is already typed is dropped: the mode's own row
    // above already is that line, and showing it twice says nothing.
    function matchRecent(mode, query) {
        const line = String(query ?? "").trim();

        return HistoryService.search(mode, line, Config.launcherMaxRows)
            .filter(entry => entry.text !== line)
            .map(entry => ({
                kind: "recent",
                id: "recent:" + mode + ":" + entry.text,
                label: entry.text,
                // The calculator keeps its result here, so a past calculation
                // reads as one. The shell has nothing honest to put under a
                // command, so it says where the row came from instead.
                sublabel: String(entry.note ?? "") !== "" ? entry.note : "Earlier",
                icon: "rotate-ccw",
                badge: "",
                secondaryIcon: "trash-2",
                secondaryDestroys: true,
                recentMode: mode,
                fill: entry.text
            }));
    }

    function matchCalculator(query) {
        const line = String(query).trim();
        const past = root.matchRecent("calculator", line);

        if (line === "")
            return past;

        const outcome = CalculatorService.evaluate(query);

        if (!outcome.ok) {
            // A half-typed expression is the normal case, not a failure worth
            // an error row — "2+" is on the way to "2+2". The history stays
            // up underneath either way, so the mode never goes blank while
            // you are mid-expression.
            if (outcome.error === "")
                return past;

            return [{
                kind: "note",
                id: "calc-error",
                label: outcome.error,
                sublabel: query,
                icon: "calculator",
                badge: ""
            }].concat(past);
        }

        return [{
            kind: "calc",
            id: "calc",
            label: outcome.text,
            sublabel: query + "  ·  Enter copies",
            icon: "calculator",
            badge: "",
            value: outcome.text,
            // Kept so activating the row can remember what produced it. The
            // sublabel above is prose and the wrong thing to parse back out.
            expression: line
        }].concat(past);
    }

    function matchEmoji(query) {
        return EmojiService.search(query, root.fetchLimit)
            .map(entry => ({
                kind: "emoji",
                id: entry.emoji,
                label: entry.name,
                sublabel: entry.keywords,
                icon: "",
                badge: "",
                // Enter types it; Shift+Enter and right click copy it
                // instead. No `secondaryIcon`: emoji render as grid cells
                // (LauncherCell) and a 45px cell has no room for a button, so
                // naming one here would promise something nothing draws.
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
        const past = root.matchRecent("shell", line);

        if (line === "")
            return past;

        const out = [{
            kind: "command",
            id: "run",
            label: line,
            sublabel: "Run  ·  Shift+Enter in " + Config.terminal,
            icon: "terminal",
            badge: "",
            command: line
        }];

        // History before completions: a line you have actually run is a
        // better guess at what you mean than a binary that merely starts the
        // same way, and it is the one that may carry arguments.
        for (let i = 0; i < past.length; i++)
            out.push(past[i]);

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
        return WindowsService.search(query, root.fetchLimit)
            .map(window => ({
                kind: "window",
                id: window.address,
                label: window.title !== "" ? window.title : window.appClass,
                sublabel: window.workspace !== ""
                    ? window.appClass + "  ·  workspace " + window.workspace
                    : window.appClass,
                icon: "app-window-mac",
                badge: "",
                // Enter switches to the window; the button closes it. The
                // switcher is already the one place every window is named, so
                // the list you find a window in is the list you get rid of one
                // from — and it destroys something, so it is red.
                secondaryIcon: "x",
                secondaryDestroys: true,
                address: window.address,
                appClass: window.appClass
            }));
    }

    // The themes, as rows carrying their own swatch.
    //
    // The *current* one is marked rather than hidden or reordered: a list that
    // moved the active theme to the top would move every other row every time
    // you picked one, and a list that hid it would make "which am I wearing?"
    // unanswerable from the one surface that lists them all.
    function matchTheme(query) {
        return ThemeService.match(query)
            .map(theme => ({
                kind: "theme",
                id: theme.id,
                label: theme.name,
                sublabel: theme.id === ThemeService.theme
                    ? "Current" : (theme.dark ? "Dark" : "Light"),
                icon: theme.icon,
                badge: "",
                // Drawn as a filled circle in the row's icon slot — the colour
                // *is* the description, so the row shows one rather than
                // naming it. LauncherRow reads this and nothing else does.
                swatch: theme.swatch !== undefined ? String(theme.swatch) : "",
                themeId: theme.id
            }));
    }

    function matchWallpaper(query) {
        return WallpaperService.search(query, root.fetchLimit)
            .map(entry => ({
                kind: "wallpaper",
                id: entry.url,
                // Kept for the search to match on, and for nothing else: the
                // tile is the picture and the mode shows no text at all
                label: entry.name,
                sublabel: "",
                icon: "image",
                badge: "",
                // Drawn as the tile. The same field the clipboard's image
                // clips use, which is what lets one cell render both.
                image: entry.url,
                url: entry.url
            }));
    }

    function matchClipboard(query) {
        return ClipboardService.search(query, root.fetchLimit)
            .map(clip => ({
                kind: "clip",
                id: clip.id,
                // A text clip's label is its content and its sublabel is
                // nothing — the preview wants the whole row before it elides.
                // An image clip has no text at all, so it gets both: a name,
                // and its format, size and age underneath.
                label: clip.label,
                sublabel: clip.detail,
                icon: clip.isImage ? "image" : "clipboard",
                badge: "",
                // The thumbnail, when the clip is an image whose file was
                // found. The row falls back to the glyph above when it is not
                // — see ClipboardService's note on the image index.
                image: clip.image,
                // Enter promotes the clip; the button drops it from the
                // history, which is the one second action that destroys
                // something — hence the flag, which is what reddens it
                secondaryIcon: "trash-2",
                secondaryDestroys: true,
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
        root.pendingCurrent = false;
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
        else if (id === "wallpaper") {
            WallpaperService.load();
            // Open with the keyboard on the wallpaper that is up, so the
            // outline starts on what you are looking at
            root.pendingCurrent = true;
        }

        // The two modes that keep a history. Read here rather than wherever
        // the rows are built, for the reason above: a file read inside the
        // `results` binding would be a side effect of evaluating a property.
        if (id === "calculator" || id === "shell")
            HistoryService.load();
    }

    // Enter a mode, remembering where we came from so back can retrace it.
    function enterMode(id, query) {
        if (id === root.mode) {
            // Re-entering the mode you are in is a reset of its query, not a
            // step deeper — pushing here is what would let a space typed twice
            // in Apps build a trail of Apps entries.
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

    // Turn a whole page at once, in a grid.
    //
    // `moveSelection(pageSize)` is not this: moving the selection to the first
    // cell of the next page makes `ensureVisible` scroll by the one line needed
    // to show it, so the window advances a line rather than a page. Here the
    // window itself moves by `visibleLines` and the selection keeps its column
    // and its row within the page.
    function page(delta) {
        if (root.count === 0)
            return;

        const columns = root.columns;
        const lines = Math.ceil(root.count / columns);
        const last = Math.max(0, lines - root.visibleLines);

        const target = Math.max(0, Math.min(last,
            Math.floor(root.windowStart / columns) + delta * root.visibleLines));
        const column = root.selectedIndex % columns;

        root.windowStart = target * columns;
        root.selectedIndex = Math.min(root.count - 1, target * columns + column);
    }

    // Scroll the window the least amount that puts the selection inside it,
    // then keep it in range. Wrapping from the last row to the first lands
    // outside the window in one step, which this turns into a jump to the top
    // rather than a scroll through everything in between.
    // In units of *lines*, not of results, which is what makes it correct for
    // a grid.
    //
    // Scrolling a grid by single results renumbers its columns under the
    // selection — the same tile moves sideways by one each time the window
    // advances, which reads as shearing rather than scrolling. Rounding a
    // result-based window down to a column boundary afterwards fixes the
    // shear but can push the selection back out of view when the page is only
    // a line or two deep. Working in lines from the start has neither problem,
    // and collapses to the old arithmetic for the list modes, where a line is
    // a row.
    function ensureVisible() {
        const columns = root.columns;
        const lines = Math.ceil(root.count / columns);
        const line = Math.floor(root.selectedIndex / columns);

        let first = Math.floor(root.windowStart / columns);

        if (line < first)
            first = line;
        else if (line >= first + root.visibleLines)
            first = line - root.visibleLines + 1;

        first = Math.max(0, Math.min(first, lines - root.visibleLines));

        root.windowStart = first * columns;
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
            // Remembered on the way out, which is the whole rule for a
            // history here: this is the expression you decided was finished,
            // not the thirty on the way to it
            HistoryService.remember("calculator", item.expression, item.value);
            IslandService.finishLauncher();
            return;

        // Typed into whatever you were writing in, not copied — see
        // EmojiService.type. Closing first is load-bearing here rather than
        // just tidy: the island is holding the keyboard, and the emoji cannot
        // be typed anywhere until it has given it back.
        case "emoji":
            IslandService.finishLauncher();
            EmojiService.type(item.emoji);
            return;

        case "command":
            HistoryService.remember("shell", item.command, "");
            IslandService.finishLauncher();
            CommandService.run(item.command);
            return;

        // A line out of a mode's own history. It goes back in the field
        // rather than being acted on — see matchRecent — so the launcher
        // stays open and the mode's Enter is what finishes the job.
        case "recent":
            root.setQuery(item.fill);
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

        // Picking a wallpaper keeps the launcher open, deliberately — it is
        // the one terminal action whose result is *behind* the launcher, and
        // closing to look at it would mean reopening to try the next one.
        // Choosing is cheap and reversible, so it behaves like browsing.
        case "wallpaper":
            WallpaperService.select(item.url);
            return;

        // A theme stays open for exactly the same reason, and more so: the
        // whole point of listing six colour schemes is trying them against
        // each other, and the thing being judged is the surface the launcher is
        // sitting on.
        case "theme":
            ThemeService.setTheme(item.themeId);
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

    // Shift+Enter, a right click, or the button a row puts up for it.
    //
    // Five kinds of row have a second thing to do: shell runs the command in a
    // terminal instead of detached, emoji copies rather than types, clipboard
    // drops the clip, a history line is forgotten, a window is closed. The
    // rows that have one say so with `secondaryIcon`, which is what puts the
    // button on them. Everywhere else this falls through to the primary action
    // rather than doing nothing, so the key never feels broken.
    function activateSecondary(index) {
        const item = root.results[index ?? root.selectedIndex];
        if (!item)
            return;

        if (item.kind === "command") {
            HistoryService.remember("shell", item.command, "");
            IslandService.finishLauncher();
            CommandService.runInTerminal(item.command);
            return;
        }

        // The clipboard, for an emoji that is going somewhere this cannot type
        // into — a password box, a remote session, a note for later
        if (item.kind === "emoji") {
            EmojiService.copy(item.emoji);
            IslandService.finishLauncher();
            return;
        }

        // The second actions that are not terminal: the launcher stays open,
        // deliberately. All three are things you do more than once in a row —
        // pruning a history, clearing out clips, closing the windows you
        // found you had left open — and closing after each would make it one
        // open per item.
        if (item.kind === "clip") {
            ClipboardService.remove(item.clipId);
            return;
        }

        if (item.kind === "recent") {
            HistoryService.forget(item.recentMode, item.fill);
            return;
        }

        if (item.kind === "window") {
            WindowsService.close(item.address);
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
        // The wallpaper mode opens on the wallpaper in use. Done here rather
        // than in prepareMode because the rows do not exist yet at that point
        // — the first entry of a session is still scanning the directory — and
        // cleared on the first row list that can satisfy it, so arrowing away
        // is not undone on the next rebuild.
        if (root.pendingCurrent && root.count > 0) {
            const at = WallpaperService.currentIndex;
            if (at >= 0) {
                root.pendingCurrent = false;
                root.selectedIndex = at;
                root.ensureVisible();
                return;
            }
        }

        if (root.selectedIndex >= root.count)
            root.selectedIndex = Math.max(0, root.count - 1);

        root.ensureVisible();
    }
}
