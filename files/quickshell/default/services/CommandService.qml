pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

import "../config"

// Executables on $PATH, and running things, for the launcher's shell mode.
//
// The PATH is scanned once per session and cached. It is a few thousand names
// on a NixOS profile, and re-listing it on every keystroke would spawn a
// process per character for a list that does not change; filtering the cached
// array is instant by comparison.
Singleton {
    id: root

    property var executables: []
    property bool loaded: false

    function load() {
        if (root.loaded || scan.running)
            return;

        scan.running = true;
    }

    // Executables whose name begins with the query, then those that contain
    // it. A command is something you are part-way through typing, so a prefix
    // match is almost always the one wanted — "fire" should offer firefox
    // before "xdg-open-firefox-wrapper".
    function search(query, limit) {
        const needle = String(query ?? "").toLowerCase().trim();
        const max = limit ?? 8;
        const out = [];

        if (needle === "")
            return out;

        const prefix = [];
        const contains = [];

        for (let i = 0; i < root.executables.length; i++) {
            const name = root.executables[i];
            if (name.startsWith(needle))
                prefix.push(name);
            else if (name.indexOf(needle) >= 0)
                contains.push(name);

            // The lists are already sorted, so there is no point collecting
            // more than can be shown
            if (prefix.length >= max)
                break;
        }

        for (let i = 0; i < prefix.length && out.length < max; i++)
            out.push(prefix[i]);
        for (let i = 0; i < contains.length && out.length < max; i++)
            out.push(contains[i]);

        return out;
    }

    // Run a command line. `sh -c` rather than splitting it here, so the things
    // people type into a shell box — pipes, redirections, quoting, $HOME —
    // mean what they look like they mean.
    function run(command) {
        const line = String(command ?? "").trim();
        if (line === "")
            return;

        Quickshell.execDetached(["sh", "-c", line]);
    }

    // Run it in a terminal instead, for anything with output worth reading or
    // that waits for input. `-e` is ghostty's "execute this" flag.
    function runInTerminal(command) {
        const line = String(command ?? "").trim();
        if (line === "")
            return;

        Quickshell.execDetached([Config.terminal, "-e", "sh", "-c", line]);
    }

    Process {
        id: scan

        // Every $PATH entry listed once, deduplicated and sorted. `ls` rather
        // than a find: these directories are flat and the names are all that
        // is wanted. Failures are swallowed per directory, since a $PATH
        // naming somewhere that does not exist is normal.
        command: ["sh", "-c",
            "for d in $(echo \"$PATH\" | tr ':' ' '); do"
            + " [ -d \"$d\" ] && ls -1 \"$d\" 2>/dev/null;"
            + " done | sort -u"]

        stdout: StdioCollector {
            onStreamFinished: {
                const names = String(text || "").split("\n");
                const out = [];

                for (let i = 0; i < names.length; i++) {
                    const name = names[i].trim();
                    if (name !== "")
                        out.push(name);
                }

                root.executables = out;
                root.loaded = true;
            }
        }
    }
}
