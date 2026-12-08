pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

import "../config"

// Which theme the desktop is meant to be wearing.
//
// **This service owns the choice; `Config.themes` owns what there is to
// choose.** That split is the point: a theme is a configuration fact and which
// one is picked is a session fact, so adding a colour scheme is appending an
// entry to Config and touching nothing here or in any view.
//
// **It is still deliberately a stub in one respect**: picking a theme changes
// `theme` and changes nothing on screen, because Config still holds one
// hardcoded palette and nothing reads this yet. When theming becomes real this
// is the one place that has to change — each entry grows the palette it names,
// Config's own colours become reads of the active one — and the launcher's
// theme mode keeps working untouched.
//
// It is a service rather than booleans in a view because the choice is the part
// that has to survive: the island's dark-mode button was a placeholder toggle
// whose state lived in ActionsView until R-E1 moved it out, and putting the
// replacement anywhere else would be making the same mistake again.
Singleton {
    id: root

    // Read straight through from Config, not restated. The launcher's theme
    // mode, the IPC and `current` all go through this one alias, so there is
    // exactly one list.
    readonly property var themes: Config.themes

    // Which one is picked. Dark, because that is what Config's palette actually
    // is — so the state starts out telling the truth rather than claiming a
    // light theme nothing has applied.
    property string theme: "dark"

    // The colour the launcher draws beside a theme's name, "" for an entry that
    // names none. A theme is recognised by looking at it, so the row shows one
    // rather than describing it.
    readonly property string swatch:
        root.current !== null && root.current.swatch !== undefined
            ? String(root.current.swatch) : ""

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
