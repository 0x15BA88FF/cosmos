pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

import "../config"

// Which theme the desktop is meant to be wearing.
//
// **This service owns the choice; `Themes` owns what there is to choose.**
// That split is the point: a theme is a configuration fact and which one is
// picked is a session fact, so adding a colour scheme is appending an entry to
// `config/Themes.qml` and touching nothing here or in any view.
//
// **It is no longer a stub.** It used to say, in this spot, that picking a
// theme changed `theme` and nothing on screen — and that when theming became
// real, each entry would grow the palette it names, Config's colours would
// become reads of the active one, and the launcher's theme mode would keep
// working untouched. That is exactly what happened, and the prediction about
// the launcher held: not a line of that view changed to gain ten themes.
//
// The list moved from `Config.themes` to `Themes.all` to break a cycle rather
// than for tidiness: `Config` now reads the active token set from here, so
// this reading the list back out of `Config` would have been a load-order trap
// — the kind that resolves to `undefined` rather than to an error.
//
// It is a service rather than booleans in a view because the choice is the part
// that has to survive: the island's dark-mode button was a placeholder toggle
// whose state lived in ActionsView until R-E1 moved it out, and putting the
// replacement anywhere else would be making the same mistake again.
Singleton {
    id: root

    // Read straight through from `Themes`, not restated. The launcher's theme
    // mode, the IPC and `current` all go through this one alias, so there is
    // exactly one list.
    readonly property var themes: Themes.all

    // ---- what everything else actually reads ---------------------------
    //
    // The active theme's shadcn roles, and its accents. `Config` turns these
    // into the named colours views bind to, so a view never reaches in here —
    // it says `Config.card` and this is what decides what that means today.
    //
    // Plain reads of a function, so changing `theme` re-evaluates both and
    // every colour in the shell follows in the same frame.
    readonly property var tokens: Themes.tokensFor(root.theme)

    // A theme's four-band preview, for the launcher's rows. Delegated rather
    // than computed here, so what a theme looks like in miniature stays
    // beside what it is made of.
    function palette(id: string): var { return Themes.paletteFor(id); }
    readonly property var accents: Themes.accentsFor(root.theme)

    // Which one is picked. Dark, because that is what Config's palette actually
    // is — so the state starts out telling the truth rather than claiming a
    // light theme nothing has applied.
    property string theme: "dark"

    // ---- the choice outlives the process -------------------------------
    //
    // It did not, until now: picking a theme changed the session and a shell
    // restart put it back to dark. Written on every change and read once at
    // startup.
    //
    // What is written is the id *and* the colours it resolved to. The id is
    // for this service coming back up; the colours are for the lock screen,
    // which is a separate Quickshell configuration and cannot import any of
    // this (see Config.themeStatePath). Publishing the resolved set rather
    // than the name means the lock needs no copy of the palette, no copy of
    // the theme table, and nothing to keep in step with either.
    property bool loaded: false

    // Colours as strings, because a QML `color` does not survive JSON.
    //
    // `JSON.stringify` of a colour writes out the *object* — r, g, b, a, three
    // hsv components, three hsl ones and `valid` — so the first version of this
    // file was 8kB of expanded structs where the accents should have been, and
    // nothing could have read a colour back out of it. The tokens looked fine
    // only because most of them are still the palette's own strings; `scrim`
    // and `shadow` are `Qt.rgba` and were objects too.
    //
    // `String(colour)` gives `#rrggbb`, or `#aarrggbb` when there is alpha —
    // both of which Qt parses straight back into a colour.
    function flatten(group): var {
        const out = {};

        for (const key in group)
            out[key] = String(group[key]);

        return out;
    }

    function publish(): void {
        if (!root.loaded)
            return;

        state.setText(JSON.stringify({
            id: root.theme,
            dark: root.dark,
            tokens: root.flatten(root.tokens),
            accents: root.flatten(root.accents)
        }, null, 2));
    }

    // Deferred, and it has to be.
    //
    // `tokens` and `accents` are bindings on `theme`, and a change handler runs
    // *before* the bindings that depend on the same change have re-evaluated —
    // so publishing straight from here wrote the new id beside the previous
    // theme's colours. Measured: switching to Gruvbox produced `"id":
    // "gruvbox"` over `"background": "#09090b"`, which is Dark's.
    //
    // `Qt.callLater` puts the write after the current evaluation settles, and
    // coalesces a burst of changes into one file write besides.
    onThemeChanged: Qt.callLater(root.publish)

    Component.onCompleted: {
        const raw = String(state.text() ?? "").trim();

        if (raw !== "") {
            try {
                const saved = JSON.parse(raw);
                if (saved.id !== undefined && root.entry(String(saved.id)) !== null)
                    root.theme = String(saved.id);
            } catch (e) {
                // A truncated or hand-mangled file is not worth refusing to
                // start over; the default theme is a fine answer.
            }
        }

        // Only now, so the read above cannot trigger a write of what it just
        // read — and so a first run writes the file rather than waiting for
        // someone to change the theme before the lock can see anything.
        root.loaded = true;
        root.publish();
    }

    FileView {
        id: state

        path: Config.themeStatePath

        // Read synchronously on the first `text()`, so the startup read above
        // is a complete read and not the start of one
        blockLoading: true
        atomicWrites: true

        // The lock reads this file; nothing writes it but us, so watching it
        // would only be watching our own writes come back
        watchChanges: false

        // A first run has no file, which is ordinary and not an error
        printErrors: false
    }

    // Case-insensitive match over a theme's name and its id, so "nord" and
    // "Rosé" both find their entry. Substring rather than fuzzy, matching what
    // LauncherService does for applications and actions.
    function match(query: string): var {
        const needle = String(query ?? "").trim().toLowerCase();

        if (needle === "")
            return root.themes;

        return root.themes.filter(theme =>
            String(theme.name).toLowerCase().includes(needle)
                || String(theme.id).toLowerCase().includes(needle));
    }

    readonly property var current: root.entry(root.theme)

    // Whether the picked theme is a dark one. The single question a consumer
    // would ask, kept here so consumers do not each re-derive it from the id.
    readonly property bool dark: root.current !== null ? root.current.dark : true

    readonly property string themeName:
        root.current !== null ? root.current.name : root.theme

    function entry(id: string): var {
        for (const theme of root.themes)
            if (theme.id === id)
                return theme;

        return null;
    }

    // Ignores an unknown id rather than storing it: an id that matches no entry
    // would leave `current` null and every label blank, and a typo'd IPC call
    // is not worth that.
    function setTheme(id: string): void {
        if (root.entry(id) !== null)
            root.theme = id;
    }

    // Step to the next theme in the list, wrapping. What a single keybind
    // bound to "change the theme" wants.
    function nextTheme(): void {
        const at = root.themes.findIndex(theme => theme.id === root.theme);
        root.theme = root.themes[(at + 1) % root.themes.length].id;
    }

    IpcHandler {
        target: "theme"

        // quickshell ipc call theme set light
        function set(id: string): void { root.setTheme(id); }
        function next(): void { root.nextTheme(); }
        function get(): string { return root.theme; }

        function list(): string {
            return JSON.stringify(root.themes.map(theme => theme.id));
        }
    }
}
