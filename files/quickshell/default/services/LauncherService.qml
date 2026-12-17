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
            id: "dictionary",
            name: "Dictionary",
            // "?" is the one prefix that is worth a shift. The others are
            // unshifted because picking an emoji or a clip is something you
            // do in passing and the mode should cost one key; a word you do
            // not know is a deliberate stop, and "?" is what the question
            // already looks like. The alternatives left unshifted — "-",
            // "[", "`" — say nothing about a dictionary, and a prefix that
            // has to be remembered rather than recognised is the one nobody
            // uses.
            prefix: "?",
            icon: "book-open",
            accent: Config.skyColor,
            hint: "Define a word",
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
        },
        {
            id: "keybinds",
            name: "Keybinds",
            // "-" because it is unshifted and it is the last punctuation key
            // left that says anything: a row of keys is what this lists, and
            // the alternatives are taken ("/" Actions, "." Emoji, ";"
            // Clipboard, "," Wallpaper, "'" Theme, "]" Windows, "\\" Shell,
            // "=" Calculator, "?" Dictionary).
            //
            // Worth saying out loud because this is the mode people reach for
            // when they have forgotten a key: it is also reachable by opening
            // the launcher and typing "key", since the base view searches mode
            // names. A cheatsheet that can only be found by remembering its
            // own shortcut would be a joke at the user's expense.
            prefix: "-",
            icon: "keyboard",
            accent: Config.amberColor,
            hint: "Look up a keyboard shortcut",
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

    // Where "back" goes: the mode the launcher opened into. The base view for
    // a bare Super tap, or the mode itself when a keybind opened straight into
    // one (Super+Space into Apps).
    //
    // **The modes are siblings, not a stack.** This used to be a trail — every
    // mode change pushed the mode it left, so back retraced the exact route in
    // — and Tab is a mode change like any other, so cycling through four modes
    // to find the right one left four rungs to climb back down. The route
    // taken is not a place the user wants returned to: Tab is them *looking*
    // for a mode, not descending through them. So back is one press from any
    // mode to the one the session started in, and from there it leaves the
    // launcher.
    //
    // The dictionary's entry panel is the one real level inside a mode, and it
    // is handled separately in `goBack` because it is not a mode at all.
    property string rootMode: root.baseMode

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
    // directory scan, so for a frame or two there is no row to put it on. And
    // it has to be consumed rather than re-applied, or arrowing away from the
    // current wallpaper would snap straight back to it.
    property bool pendingCurrent: false

    // ---- the dictionary's entry panel -----------------------------------
    //
    // The one surface inside the launcher that is not a list of rows: every
    // sense of one word in one part of speech, as a page of text that
    // scrolls. The word and the part of speech while it is open, "" when it
    // is not.
    //
    // A level rather than a mode, and deliberately not in the registry: a
    // mode is something you can type your way into, and there is no prefix
    // that could mean "the noun senses of the word I just typed". So it is
    // reached from a row and left by the same Escape, Backspace, right click
    // and backdrop that leave every other level — see `goBack`, which treats
    // it as the innermost rung of the island's one back stack.
    property string entryWord: ""
    property string entryPos: ""

    readonly property bool entryOpen: root.entryWord !== ""

    // What the panel prints, and the whole of what it needs: the view
    // renders these and asks nothing else of anything.
    readonly property var entrySenses: root.entryOpen
        ? DictionaryService.sensesFor(root.entryWord, root.entryPos) : []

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
    // Emoji and keybinds are the exceptions: 0 means "all of them". Both are
    // modes you browse rather than modes you take the top few answers from,
    // and a cap here was the reason the emoji grid stopped after a few pages —
    // the rest of Unicode was loaded and unreachable. The launcher still only
    // creates the visible window, so the full result array is a list of
    // objects and not a list of delegates.
    //
    // Keybinds has the same shape and a smaller number: there are eighty-odd
    // binds and `pageSize * 3` is twenty-four, so capping it would have hidden
    // two thirds of the cheatsheet behind a search box — in the one mode whose
    // whole job is answering "what are my keys" for someone who does not yet
    // know what to search for.
    readonly property int fetchLimit:
        (root.mode === "emoji" || root.mode === "keybinds")
            ? 0 : root.pageSize * 3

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
        if (root.mode === "dictionary")
            return root.matchDictionary(root.query);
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
        if (root.mode === "keybinds")
            return root.matchKeybinds(root.query);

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

        // The dictionary owns all four of its nothings, because it has one
        // the others do not: its answer arrives *after* the keystroke that
        // asked for it, so an empty list can also mean "not back yet". Saying
        // "no entry" during the quarter second before the subprocess returns
        // would call every word unknown on the way to defining it.
        if (root.mode === "dictionary") {
            if (DictionaryService.unavailable)
                return DictionaryService.missing
                    ? "WordNet missing — rebuild to install it"
                    : "WordNet could not be read: " + DictionaryService.lastError;

            const line = root.query.trim();
            const word = DictionaryService.normalise(line);

            if (line === "")
                return "Type a word";
            if (word !== "" && (DictionaryService.busy
                    || !DictionaryService.known(word)))
                return "Looking up “" + word + "”…";

            return "No entry for “" + line + "”";
        }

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
                // reads as one, and the dictionary keeps the sense that was
                // copied. The shell has nothing honest to put under a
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

    // One row per part of speech the word has, then the words looked up
    // before.
    //
    // *Not* one row per sense, which is what this mode did first. A word is
    // two questions of very different sizes — "noun or verb here?" is a
    // two-word answer, "what does it mean?" is a paragraph — and putting the
    // second in the first's rows gave eight rows of elided sentence where two
    // words were wanted. So the list answers the first and Enter opens the
    // second: see `openEntry` and the entry panel in LauncherView.
    //
    // Nothing here starts a lookup. DictionaryService watches the mode and
    // the query itself and fills its cache behind this, which only reads it —
    // a subprocess spawned from inside the `results` binding would be a side
    // effect of evaluating a property, once per keystroke.
    function matchDictionary(query) {
        const line = String(query ?? "").trim();
        const word = DictionaryService.normalise(line);
        const past = root.matchRecent("dictionary", line);

        if (word === "")
            return past;

        const parts = DictionaryService.parts(word);

        const out = parts.map(part => ({
            kind: "entry",
            id: "entry:" + word + ":" + part.pos,
            label: part.pos,
            // How many meanings are behind the row, and the words they share
            // — which is as much as a subtitle can say about a paragraph, and
            // enough to tell the noun you meant from the one you did not.
            sublabel: [
                part.count === 1 ? "1 sense" : part.count + " senses",
                part.preview
            ].filter(text => text !== "").join("  ·  "),
            icon: "book-open",
            badge: "",
            word: word,
            pos: part.pos
        }));

        // Then the words it might have been.
        //
        // Below the entry when there is one and the whole list when there is
        // not, which is the same rule the rest of the mode follows: what you
        // asked for first, what you might have meant after. It is also what
        // makes the mode usable for a word you cannot spell — `wn` knows a
        // headword or nothing, so "definately" is an empty list until
        // something ranks it against the words that exist.
        //
        // Fewer of them while an entry is showing: the suggestions are then a
        // footnote to an answer rather than the answer.
        const suggestions = DictionaryService.suggest(word,
            parts.length > 0 ? Config.launcherSuggestionsAside
                             : root.fetchLimit);

        for (let i = 0; i < suggestions.length; i++) {
            out.push({
                kind: "word",
                id: "word:" + suggestions[i],
                label: suggestions[i],
                // Said out loud, because a row that looks like a result and
                // behaves like a correction is a row that gets activated by
                // accident
                sublabel: "Look this up instead",
                icon: "search",
                badge: "",
                // Put in the field rather than looked up behind the scenes,
                // like a history row: the correction becomes the query, so
                // the next thing typed carries on from the right word
                fill: suggestions[i]
            });
        }

        // History under both, unlike the shell mode: a word you looked up
        // before is a way back *into* the mode, and the word being typed now
        // outranks it.
        for (let i = 0; i < past.length; i++)
            out.push(past[i]);

        return out;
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

    // The keybinds, as a cheatsheet.
    //
    // Grouping is carried by the order and by the sublabel rather than by
    // header rows. Headers were the first instinct and the wrong one: every
    // row here is selectable, and the view's paging maths — `pageSize`,
    // `windowStart`, `ensureVisible` — assumes a flat list of uniform rows it
    // can index into. Interleaving rows that cannot be selected would have
    // meant teaching all four of those to skip, for a visual gain that
    // sorting already delivers, since consecutive rows share a group and the
    // sublabel names it.
    //
    // The combo rides in `badge`, which is the one slot on the row built to
    // hold a key — the base view already uses it to teach the mode prefixes.
    function matchKeybinds(query) {
        return BindsService.search(query, root.fetchLimit)
            .map(bind => ({
                kind: "keybind",
                id: bind.id,
                label: bind.action,
                sublabel: bind.group,
                icon: BindsService.groupIcon(bind.group),
                badge: bind.combo
            }));
    }

    // The themes, as rows carrying their own palette.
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
                // No icon. The row used to draw one filled circle with a glyph
                // on it, on the reasoning that a shape per row scans faster
                // than a column of coloured discs. At ten themes the glyphs
                // had run out of things to say — four were plain shapes
                // standing in for "a grey base" — while the single circle
                // could only ever show a theme's colour, never its palette.
                icon: "",
                badge: "",
                // Four bands of the theme's own ramp, in the row's icon slot.
                // The palette *is* the description. LauncherRow reads this and
                // nothing else does.
                palette: ThemeService.palette(theme.id),
                themeId: theme.id
            }));
    }

    function matchWallpaper(query) {
        const out = WallpaperService.search(query, root.fetchLimit)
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

        // "Any of them", as the first tile.
        //
        // It was a button in the input row's corner, on the argument that it
        // acts on the mode rather than on a row. That argument was wrong:
        // picking at random is a *choice among the wallpapers*, so it belongs
        // in the grid of wallpapers, where the thing you came to do is. A tile
        // with no picture, which is why `cellIcon` exists (see LauncherCell).
        //
        // Only while the whole set is showing. With a query typed the grid
        // means "these ones", and `pickRandom` chooses from every wallpaper
        // there is — a tile that ignores the filter it is sitting under is a
        // promise the row does not keep. One wallpaper is nothing to randomise
        // over, which is the same test the old button used.
        if (String(query ?? "").trim() === "" && WallpaperService.entries.length > 1)
            out.unshift({
                kind: "wallpaper-random",
                id: "wallpaper:random",
                label: "Random",
                sublabel: "",
                icon: "shuffle",
                badge: "",
                image: "",
                // What makes it a tile without a picture
                cellIcon: "shuffle",
                url: ""
            });

        return out;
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
        // Typing is a new question. The entry panel closes rather than
        // sitting over a list it no longer belongs to — it is the senses of
        // the word that *was* in the field.
        root.closeEntry();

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

    // Switch mode outright. Restores that mode's remembered row: the index may
    // be past the end of the incoming result list, which onResultsChanged
    // clamps once the list settles.
    function applyMode(id, query) {
        root.pendingCurrent = false;
        root.closeEntry();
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
        else if (id === "keybinds")
            BindsService.refresh();
        else if (id === "clipboard")
            ClipboardService.refresh();
        else if (id === "dictionary")
            DictionaryService.prepare();
        else if (id === "wallpaper") {
            WallpaperService.load();
            // Open with the keyboard on the wallpaper that is up, so the
            // outline starts on what you are looking at
            root.pendingCurrent = true;
        }

        // The modes that keep a history. Read here rather than wherever the
        // rows are built, for the reason above: a file read inside the
        // `results` binding would be a side effect of evaluating a property.
        if (id === "calculator" || id === "shell" || id === "dictionary")
            HistoryService.load();
    }

    // Enter a mode, keeping the row the mode being left was sitting on.
    //
    // Nothing is recorded about where this came from, because back does not
    // retrace any more — see `rootMode`. What *is* kept is the selection, which
    // is what makes moving between modes and returning feel like the same
    // session rather than a fresh open.
    function enterMode(id, query) {
        if (id === root.mode) {
            // Re-entering the mode you are in is a reset of its query, not a
            // step anywhere: a space typed twice in Apps is still Apps.
            root.query = query ?? "";
            root.selectedIndex = 0;
            root.windowStart = 0;
            return;
        }

        root.rememberSelection();
        root.applyMode(id, query);
    }

    // One level back inside the launcher: out of whatever mode is showing and
    // back to the one the session started in, however many modes Tab visited on
    // the way. Returns false when it is already there, so the caller decides
    // what "back" means above the launcher — handing the pill back to the
    // island, or closing it.
    //
    // Only IslandService.back() calls this. The launcher's levels are the
    // innermost rung of the island's one back stack rather than a private
    // stack with its own keys, so Backspace and the backdrop reach them
    // through the same path everything else uses.
    function goBack() {
        // The entry panel is the innermost level there is, and it is not a
        // mode. Closing it returns to the rows it was opened from with the
        // query still in the field, which is what back means everywhere else
        // in here.
        if (root.entryOpen) {
            root.closeEntry();
            return true;
        }

        if (root.mode === root.rootMode)
            return false;

        root.rememberSelection();
        root.applyMode(root.rootMode, "");
        return true;
    }

    // Tab / Shift+Tab. A mode change like any other, and that is now the whole
    // of it: cycling leaves nothing behind to climb back down, so Tab is for
    // finding the mode you want and one Backspace is for leaving it (see
    // `rootMode`). Carries no query across: the text belongs to the mode it was
    // typed in, and keeping it would run a stale Apps query against the
    // calculator.
    function cycleMode(delta) {
        const order = root.cycleOrder;
        const at = order.indexOf(root.mode);
        const next = ((at + delta) % order.length + order.length) % order.length;
        root.enterMode(order[next], "");
    }

    // ---- the entry panel ------------------------------------------------

    // Open it on one part of speech of one word.
    //
    // The word is remembered *here*, which is the rule the calculator's
    // history follows: a history is what you used, not what you passed
    // through, and opening an entry is the keystroke where you decided this
    // was the word. The first sense goes under it, because "dog" with a
    // definition beneath is a recognisable row and "dog" alone is not.
    function openEntry(word, pos) {
        root.entryWord = word;
        root.entryPos = pos;

        const senses = DictionaryService.sensesFor(word, pos);

        HistoryService.remember("dictionary", word,
            senses.length > 0 ? senses[0].definition : "");
    }

    function closeEntry() {
        root.entryWord = "";
        root.entryPos = "";
    }

    // The entry as plain text, for the clipboard: the word and its part of
    // speech, then one numbered sense per line with its examples under it.
    // What is on screen, in the shape a note or a message wants it.
    function entryText() {
        const senses = root.entrySenses;
        const lines = [root.entryWord + " · " + root.entryPos];

        for (let i = 0; i < senses.length; i++) {
            lines.push((i + 1) + ". " + senses[i].definition);

            if (senses[i].examples !== "")
                lines.push("   " + senses[i].examples);
        }

        return lines.join("\n");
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
        // Enter in the dictionary's entry panel. There is no selected row
        // there — it is a page of text — so the one thing Enter can mean is
        // "take this with me": the whole entry goes to the clipboard and the
        // launcher finishes, exactly as the calculator's result does.
        if (root.entryOpen) {
            ClipboardService.copy(root.entryText());
            IslandService.finishLauncher();
            return;
        }

        const item = root.results[index ?? root.selectedIndex];
        if (!item)
            return;

        switch (item.kind) {
        case "mode":
            root.enterMode(item.id, "");
            return;

        case "app":
            IslandService.finishLauncher();
            if (item.entry.runInTerminal) {
                // Terminal desktop entries need a terminal emulator; execute()
                // runs them detached with no TTY attached.
                const command = (item.entry.command ?? []).filter(arg => !/^%[fFuUdDnNickvm]$/.test(arg));
                if (command.length > 0)
                    Quickshell.execDetached([Config.terminal, "-e", ...command]);
                else
                    item.entry.execute();
            } else {
                item.entry.execute();
            }
            return;

        case "calc":
            ClipboardService.copy(item.value);
            // Remembered on the way out, which is the whole rule for a
            // history here: this is the expression you decided was finished,
            // not the thirty on the way to it
            HistoryService.remember("calculator", item.expression, item.value);
            IslandService.finishLauncher();
            return;

        // A keybind row is a reference, not a button: the thing it describes
        // is already reachable by pressing the keys it names, and running it
        // from here would be a second way to do the same thing that works
        // only while the launcher happens to be holding the keyboard.
        //
        // So Enter takes the combo with you, the way the calculator and the
        // dictionary hand over their result. That is the one verb left that
        // is worth anything — writing a shortcut into notes or a message is
        // the reason to look one up and not immediately use it.
        case "keybind":
            ClipboardService.copy(item.badge);
            IslandService.finishLauncher();
            return;

        // A word the fuzzy search thinks you meant. It goes in the field
        // rather than being looked up behind your back — the same thing a
        // history row does, and for the same reason: the correction becomes
        // the query, so what you type next carries on from the right word.
        // The lookup then happens because the query changed, which is the one
        // path every other keystroke takes.
        case "word":
            root.setQuery(item.fill);
            return;

        // A part of speech of a word: open its senses. Navigation and not a
        // terminal action — the launcher stays up and Escape comes back to
        // the rows — which is the same thing entering a mode is, and the
        // reason the panel is a level rather than a view somewhere else.
        case "entry":
            root.openEntry(item.word, item.pos);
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

        // The grid's first tile: any wallpaper but the one already up. Stays
        // open for the same reason picking one does — it is the same act, and
        // pressing it again is how you keep rolling until you like one.
        case "wallpaper-random":
            WallpaperService.pickRandom();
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
        // Nothing behind the entry panel is addressable while it is up, so
        // Shift+Enter there means what Enter means rather than reaching a row
        // the panel is covering.
        if (root.entryOpen) {
            root.activate(index);
            return;
        }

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
        // A fresh open starts with no remembered rows. The memory is for moving
        // around *within* one session; carrying it across opens would have the
        // launcher come up on whatever was selected yesterday.
        root.selectionMemory = {};
        root.closeEntry();

        root.mode = modeId !== undefined && modeId !== "" ? modeId : root.baseMode;
        // Opening *is* what sets where back goes, so a launcher opened straight
        // into a mode is already at its root and Escape leaves from there
        // rather than making a detour through the mode list first.
        root.rootMode = root.mode;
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
        //
        // Found by url among the *rows*, not by an index into the wallpaper
        // list: the two are not the same list. The Random tile stands in front
        // of the pictures and a query filters them, so an index into `entries`
        // would land one tile early — opening the mode on the wallpaper before
        // the one in use, which looks exactly like the selection being wrong by
        // one and nothing saying why.
        if (root.pendingCurrent && root.count > 0) {
            const at = root.results.findIndex(row => row
                && row.kind === "wallpaper"
                && row.url === WallpaperService.effective);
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
