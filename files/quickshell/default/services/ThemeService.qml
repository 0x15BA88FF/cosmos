pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Which theme the desktop is meant to be wearing.
//
// **This service is deliberately a stub.** It owns the choice and nothing else:
// picking a theme changes `theme` here, and changes nothing on screen. Config
// still holds one hardcoded palette, and nothing reads this yet.
//
// It exists as a service rather than as three booleans in a view because the
// choice is the part that has to survive — the island's dark-mode button was a
// placeholder toggle whose state lived in ActionsView until R-E1 moved it out,
// and putting the replacement anywhere else would be making the same mistake
// again. When theming becomes real, this is the one place that has to change:
// `Config` grows a palette per entry below, binds it to `theme`, and the
// buttons in the catalogue keep working untouched.
Singleton {
    id: root

    // The themes on offer. `dark` is what a palette would be chosen by; it is
    // recorded now so the entries are not just labels.
    readonly property var themes: [
        {
            id: "light",
            name: "Light",
            icon: "sun",
            dark: false
        },
        {
            id: "dim",
            name: "Dim",
            icon: "sun-dim",
            dark: true
        },
        {
            id: "dark",
            name: "Dark",
            icon: "moon",
            dark: true
        }
    ]

    // Which one is picked. Dark, because that is what Config's palette actually
    // is — so the state starts out telling the truth rather than claiming a
    // light theme nothing has applied.
    property string theme: "dark"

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
