pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// The clipboard: putting text on it, and the history behind it.
//
// Both halves live here because they are the same subject, and because the
// history's "promote" *is* a copy — routing it through anything else would
// mean two ideas of what copying is.
//
// Writing uses `wl-copy` rather than Qt's clipboard: it forks a small process
// that holds the selection, which is what keeps the text available after the
// island has closed. Qt's clipboard belongs to this surface, and the island's
// surface goes away a moment later.
//
// History comes from clipcatd, which this system already runs as a user
// service (modules/clipcat.nix) — so the launcher reads the history the rest
// of the session already shares rather than starting its own.
Singleton {
    id: root

    // The last thing copied, so a view can confirm what happened without
    // reading the clipboard back
    property string lastCopied: ""

    // { id, preview } newest first, as clipcat reports them
    property var history: []

    property bool loaded: false

    // clipcatd is not answering — not running, or its socket is gone. A
    // different thing from an empty history, and the launcher says so.
    property bool unavailable: false

    function copy(text) {
        const value = String(text ?? "");
        if (value === "")
            return;

        // `--` so a value starting with a dash is text and not a flag
        Quickshell.execDetached(["wl-copy", "--", value]);
        root.lastCopied = value;
    }

    // Re-read on every entry into the mode rather than caching for the
    // session: a clipboard history that is one paste out of date is worse than
    // useless, and it is a single process call.
    function refresh() {
        if (list.running)
            return;

        list.running = true;
    }

    // Promote a clip: clipcat makes it the current clipboard content, so the
    // next paste gives it. Its own verb rather than get-then-copy, which would
    // round-trip the content through this process for no reason and lose
    // anything that is not text.
    function promote(id) {
        const value = String(id ?? "");
        if (value === "")
            return;

        Quickshell.execDetached(["clipcatctl", "promote", value]);
    }

    // Substring match over the previews.
    //
    // Approximate by construction: clipcat's `list` gives a flattened,
    // truncated preview per clip, and that is what gets searched. Searching
    // the full content would mean a `get` per clip — 630 processes on this
    // machine — for a launcher list that shows eight rows.
    function search(query, limit) {
        const needle = String(query ?? "").toLowerCase().trim();
        const max = limit ?? 24;
        const out = [];

        for (let i = 0; i < root.history.length && out.length < max; i++) {
            const clip = root.history[i];
            if (needle === "" || clip.preview.toLowerCase().indexOf(needle) >= 0)
                out.push(clip);
        }

        return out;
    }

    Process {
        id: list

        // `<16-hex-id>: <preview>`, newest first, one line per clip — verified
        // against a 630-clip history: clipcat flattens and truncates previews
        // itself, so there are never embedded newlines to confuse this.
        command: ["clipcatctl", "list"]

        stdout: StdioCollector {
            onStreamFinished: {
                const lines = String(text || "").split("\n");
                const out = [];

                for (let i = 0; i < lines.length; i++) {
                    const line = lines[i];
                    const split = line.indexOf(": ");
                    if (split < 0)
                        continue;

                    const id = line.slice(0, split).trim();
                    const preview = line.slice(split + 2);

                    // Ignore anything that is not an id line, so a stray
                    // warning on stdout cannot become a clip
                    if (!/^[0-9a-f]{6,}$/.test(id))
                        continue;

                    if (preview.trim() === "")
                        continue;

                    out.push({ id: id, preview: preview });
                }

                root.history = out;
                root.loaded = true;
                root.unavailable = false;
            }
        }

        // Both parameters declared, as KanataService does: naming only the
        // first leaves exitStatus's type unresolved and qmllint says so
        onExited: function (exitCode, exitStatus) {
            // A non-zero exit means clipcatd did not answer. Keep whatever
            // history was already read — a stale list still beats an empty one
            // — but say that it could not be refreshed.
            if (exitCode !== 0) {
                root.loaded = true;
                root.unavailable = root.history.length === 0;
            }
        }
    }
}
