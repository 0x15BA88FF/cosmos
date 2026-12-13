pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// The wallpaper the desktop has up, so the lock covers the session with the
// picture that was already there rather than with a slab of grey.
//
// Read straight off disk, from the same file the island's `WallpaperService`
// writes — `~/.local/state/cosmos/wallpaper`, which is `Config.wallpaperStatePath`
// over there. Not over IPC, and not from `Quickshell.stateDir`: that one is
// keyed by a hash of the configuration path, so the lock gets a different
// directory from the island and would never find the choice. Moving the
// island's state to a stable path is what made this file possible, and it
// fixed a standing bug of its own — see the comment on `wallpaperStatePath`.
//
// One read, at startup. The wallpaper cannot be changed while the screen is
// locked, so there is nothing to watch for.
Singleton {
    id: root

    readonly property string statePath:
        Quickshell.env("HOME") + "/.local/state/cosmos/wallpaper"

    // Restated rather than read from the island's Config, like everything else
    // the lock needs from it: if the two ever disagree the lock shows the old
    // picture for one session, which is a far cheaper failure than a lock
    // screen that cannot load because a path moved in the other tree.
    readonly property string fallback: "file://" + Quickshell.env("HOME")
        + "/Pictures/Wallpapers/the-architects-dream.jpg"

    property string chosen: ""

    readonly property string source: root.chosen !== "" ? root.chosen : root.fallback

    Component.onCompleted: {
        const value = String(file.text() || "").trim();
        if (value === "")
            return;

        // Tolerated because both spellings exist on disk: the file holds a
        // `file://` URL today, but older ones hold a bare path, and an Image
        // handed a bare path resolves it against the QML file's directory and
        // silently shows nothing.
        root.chosen = value.startsWith("/") ? "file://" + value : value;
    }

    FileView {
        id: file

        path: root.statePath

        // Blocking, for the same reason the island reads it blocking: the
        // wallpaper is on screen in the first frame or it is a visible flash
        // of something else
        blockLoading: true
        watchChanges: false

        // Absent until a wallpaper has ever been picked, which is ordinary
        printErrors: false
    }
}
