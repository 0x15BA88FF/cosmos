pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

import "../config"

// The wallpaper: which one is up, and which ones there are to choose from.
//
// The picture itself is drawn by modules/wallpaper/Wallpaper.qml, which only
// reads `current` and crossfades when it changes. Everything about *choosing*
// lives here, so the launcher's wallpaper mode stays a renderer the way the
// other modes are.
//
// `Config.wallpaperPath` is still the default — it is the one this shell comes
// up with before anything has ever been picked — but it is no longer the
// answer. A chosen wallpaper outlives the session, so it is state, written
// next to the launcher's history rather than in the repo.
Singleton {
    id: root

    // Where the choices come from. One flat directory, deliberately: a
    // wallpaper picker that walks a tree needs a tree to show, and this is six
    // files.
    readonly property string directory: Config.wallpaperDirectory

    // { path, url, name } sorted by name. `path` is for the shell, `url` is
    // what an Image wants, and `name` is the file without its extension —
    // which is what a row or a tile shows.
    property var entries: []

    property bool loaded: false

    // The wallpaper in use, as a file:// url ready for an Image. Empty until
    // the state file has been read, which is why `effective` and not this is
    // what the view binds to.
    property string chosen: ""

    // What is actually on screen: the choice, or the shipped default until one
    // has been made. Separate from `chosen` so "nothing has been picked yet"
    // stays distinguishable from "the default was picked" — the first should
    // follow the default if it ever changes, the second should not.
    readonly property string effective:
        root.chosen !== "" ? root.chosen : Config.wallpaperPath

    // Read the directory and the stored choice. Called on entry into the
    // launcher's wallpaper mode, like every other mode's data (see
    // LauncherService.prepareMode) — and once at startup, because the
    // wallpaper is on screen whether or not anyone opens the launcher.
    function load() {
        if (!scan.running)
            scan.running = true;

        root.readChoice();
    }

    function readChoice() {
        if (root.loaded)
            return;

        root.loaded = true;

        // Blocking, like HistoryService's: one short line, read once, and a
        // wallpaper that appears a frame late is a visible flash of the
        // default
        const value = String(file.text() || "").trim();
        if (value !== "") {
            root.chosen = value;
            return;
        }

        // Nothing at the stable path yet. Before falling back to the shipped
        // default, look where the choice used to be kept — see
        // Config.wallpaperStatePath. Adopting it is what keeps this move from
        // reading, to the one person it affects, as the wallpaper resetting
        // itself one more time.
        const legacy = String(legacyFile.text() || "").trim();
        if (legacy === "")
            return;

        root.chosen = legacy;
        file.setText(legacy);
    }

    // Where the wallpaper in use sits in `entries`, or -1 if it is not one of
    // them — a wallpaper chosen before a file was renamed, or the shipped
    // default if it lives somewhere else.
    //
    // The launcher's wallpaper mode opens with the keyboard on this, so
    // arrowing off it is how you browse: the thing you are looking at is where
    // you start from.
    readonly property int currentIndex: {
        for (let i = 0; i < root.entries.length; i++) {
            if (root.entries[i].url === root.effective)
                return i;
        }
        return -1;
    }

    // Substring match over the names, which is what the launcher searches
    function search(query, limit) {
        const needle = String(query ?? "").toLowerCase().trim();
        const max = limit ?? 24;
        const out = [];

        for (let i = 0; i < root.entries.length && out.length < max; i++) {
            const entry = root.entries[i];
            if (needle === "" || entry.name.toLowerCase().indexOf(needle) >= 0)
                out.push(entry);
        }

        return out;
    }

    function select(url) {
        const value = String(url ?? "");
        if (value === "" || value === root.chosen)
            return;

        root.chosen = value;
        file.setText(value);
    }

    // Any wallpaper but the one already up.
    //
    // Excluding the current one is the whole point of the button: "random"
    // that can land on what you are already looking at reads as a button that
    // did not work, and with six files it would do so one time in six.
    function pickRandom() {
        const options = root.entries.filter(entry => entry.url !== root.effective);
        if (options.length === 0)
            return;

        root.select(options[Math.floor(Math.random() * options.length)].url);
    }

    Process {
        id: scan

        // `ls` rather than `find`: the `find` on this system is bfs, which
        // returned nothing at all for `-maxdepth 1 -type f` here (measured).
        // `ls -1` is what the shell's other directory probes use, and for one
        // flat directory it is the simpler tool anyway.
        //
        // The directory is passed as an argument rather than spliced into the
        // script, so a path with a space or a quote in it stays one path.
        //
        // One consequence, accepted: a filename containing a newline would be
        // read as two entries and neither would load. Nothing in a wallpaper
        // directory is worth a null-delimited pipeline to defend against that.
        command: ["sh", "-c", "ls -1 -- \"$1\" 2>/dev/null", "sh", root.directory]

        stdout: StdioCollector {
            onStreamFinished: {
                const lines = String(text || "").split("\n");
                const out = [];

                for (let i = 0; i < lines.length; i++) {
                    const name = lines[i].trim();
                    if (name === "")
                        continue;

                    // Extension-matched rather than content-sniffed: `find`
                    // already told us these are files, and a stray README in a
                    // wallpaper directory should be skipped rather than handed
                    // to an Image to fail on
                    if (!/\.(jpe?g|png|webp|avif|bmp)$/i.test(name))
                        continue;

                    const path = root.directory + "/" + name;
                    out.push({
                        path: path,
                        url: "file://" + path,
                        name: name.replace(/\.[^.]+$/, "")
                    });
                }

                root.entries = out;
            }
        }
    }

    FileView {
        id: file

        path: Config.wallpaperStatePath

        // Read synchronously on the first `text()`, so `readChoice` is a
        // complete read and not the start of one
        blockLoading: true
        atomicWrites: true
        watchChanges: false

        // A first run has no file, which is the ordinary case and not an error
        printErrors: false
    }

    // Where the choice used to live, read once on first run and never written.
    // `Quickshell.stateDir` still resolves to whichever per-configuration
    // directory *this* launch hashes to, so this finds the choice only when
    // the shell is started the same way it was when the choice was made —
    // which is the common case, and the best a hashed path can offer.
    FileView {
        id: legacyFile

        path: Quickshell.stateDir + "/wallpaper"

        blockLoading: true
        watchChanges: false

        // Expected to be missing on every run after the first
        printErrors: false
    }

    // The wallpaper is up before anything asks for it, so unlike the
    // launcher's modes this does not wait to be prepared.
    //
    // The directory is ours to create, as it is for the alarms and the task
    // list: FileView writes a file, not a tree.
    Component.onCompleted: {
        Quickshell.execDetached(["mkdir", "-p", Config.cosmosStateDir]);
        root.load();
    }
}
