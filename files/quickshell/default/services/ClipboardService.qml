pragma Singleton

import Quickshell
import QtQuick

// Putting text on the Wayland clipboard.
//
// Its own singleton because two launcher modes need it — emoji copies the
// glyph, the calculator copies the result — and neither should own the other's
// way of doing it.
//
// `wl-copy` rather than Qt's own clipboard: it forks a small process that holds
// the selection, which is what keeps the text available after the island has
// closed. Qt's clipboard belongs to this surface, and the island's surface goes
// away a moment later.
Singleton {
    id: root

    // The last thing copied, so a view can confirm what happened without
    // reading the clipboard back
    property string lastCopied: ""

    function copy(text) {
        const value = String(text ?? "");
        if (value === "")
            return;

        // `--` so a value starting with a dash is text and not a flag
        Quickshell.execDetached(["wl-copy", "--", value]);
        root.lastCopied = value;
    }
}
