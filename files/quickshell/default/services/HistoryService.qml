pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// What was typed into a launcher mode before, so a mode that takes free text
// can hand it back instead of making you retype it.
//
// One service for the two modes that want it — the calculator and the shell —
// rather than a list on each, because they want the same thing: an ordered,
// deduplicated, capped set of lines keyed by mode and kept across restarts.
// The second consumer is what makes this an extraction rather than a guess
// (RULES.md L1).
//
// Lines are remembered on *activation*, never on a keystroke. A history is
// what you used, not what you passed through on the way to it — remembering
// every intermediate state of "1+" would bury the one entry worth having.
Singleton {
    id: root

    // mode id -> [{ text, note }], newest first.
    //
    // `note` is whatever the mode wants shown under the line. The calculator
    // keeps its result there so a past calculation reads as one without being
    // recomputed; the shell leaves it empty, because a command's output is not
    // something this should pretend to remember.
    property var store: ({})

    // Per mode, and deliberately short. This is the handful of lines you are
    // likely to want back, not a log: the launcher shows eight rows at a time
    // and has no use for the five hundredth entry, and the whole file is
    // rewritten on every change.
    readonly property int limit: 50

    // Whether the file has been read. Not a loading state — the read blocks —
    // but a guard so it happens once.
    property bool ready: false

    // Read the file, once.
    //
    // Called from LauncherService.prepareMode, like the emoji data and the
    // PATH scan, rather than lazily from whatever touches `store` first: that
    // would put a file read and two property writes inside the evaluation of
    // the `results` binding, which is the side-effect-in-a-binding this shell
    // keeps out of its services on purpose.
    //
    // The read blocks (see the FileView), and that is load-bearing: the first
    // thing to touch a mode's history may be a `remember`, and a remember that
    // ran before the file had been read would write its one new line over
    // everything already there.
    function load() {
        if (root.ready)
            return;

        root.ready = true;

        try {
            const value = JSON.parse(file.text() || "{}");
            if (value !== null && typeof value === "object")
                root.store = value;
        } catch (error) {
            // A file this cannot read is left behind and replaced by the next
            // write. Refusing to run the modes over it would be worse than
            // losing a history that is already unreadable.
        }
    }

    function entries(mode) {
        const rows = root.store[mode];
        return rows !== undefined ? rows : [];
    }

    // Substring match over the lines, newest first — the same shape
    // ClipboardService.search has, and approximate for the same reason: what
    // is matched is what is shown.
    function search(mode, query, limit) {
        const needle = String(query ?? "").toLowerCase().trim();
        const rows = root.entries(mode);
        const max = limit ?? root.limit;
        const out = [];

        for (let i = 0; i < rows.length && out.length < max; i++) {
            if (needle === "" || String(rows[i].text).toLowerCase().indexOf(needle) >= 0)
                out.push(rows[i]);
        }

        return out;
    }

    function remember(mode, text, note) {
        const line = String(text ?? "").trim();
        if (line === "")
            return;

        root.load();

        // Using a line again moves it to the top rather than adding a second
        // copy: the history is a set in use order, which is what makes a cap
        // this short enough to be useful.
        const kept = root.entries(mode).filter(entry => entry.text !== line);
        kept.unshift({ text: line, note: String(note ?? "") });

        root.replace(mode, kept.slice(0, root.limit));
    }

    function forget(mode, text) {
        const line = String(text ?? "");

        root.load();
        root.replace(mode, root.entries(mode).filter(entry => entry.text !== line));
    }

    // Swap one mode's list and write the lot.
    //
    // A fresh object rather than a mutation, because QML does not see a change
    // inside a `var` that is still the same object — and `store` is what the
    // launcher's rows are derived from, so a mutation would leave the list on
    // screen showing the history as it was.
    function replace(mode, rows) {
        const next = ({});
        const keys = Object.keys(root.store);

        for (let i = 0; i < keys.length; i++)
            next[keys[i]] = root.store[keys[i]];

        next[mode] = rows;
        root.store = next;

        file.setText(JSON.stringify(root.store));
    }

    FileView {
        id: file

        // Quickshell's own per-shell state directory, which it creates. This
        // is state and not configuration — it is written by use — so it does
        // not belong anywhere in the repo.
        path: Quickshell.stateDir + "/launcher-history.json"

        // Read synchronously on the first `text()`, which is what makes
        // `load()` a complete read rather than the start of one. A few
        // kilobytes, once per session.
        blockLoading: true

        // Rewritten whole on every activation, so an interrupted write must
        // not be able to leave a half file behind
        atomicWrites: true

        // Nothing else writes it; watching would only cost a notification per
        // write of our own
        watchChanges: false

        // A first run has no file. That is the ordinary case, not an error
        // worth a line in the log.
        printErrors: false
    }
}
