pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

import "../config"

// The clock panel's sticky notes: write something down, and it is still there
// next week.
//
// Built the way TasksService is and persisted for the same reason — a note is
// not a thing you are watching, it is a thing you wrote — so the differences
// are what is worth reading here:
//
// **A note is a block, not a line.** The task list is one line with a check on
// it; a note is several lines with no state but its colour. That is why the
// page is a grid of cards rather than a column of rows, and why opening one is
// a mode rather than a hover affordance: there is nothing to tick, so the only
// gesture a card has is "open me".
//
// **The draft is a real note with a real id.** Adding one creates it in the
// list immediately and opens the editor on it, rather than holding an unsaved
// object somewhere and committing it later. An empty note is then just an empty
// note — discarded on close by `tidy()` if nothing was typed — which means the
// editor has exactly one code path instead of a new-note one and an
// existing-note one that must agree about every field.
//
// Written to `Config.noteStatePath` (~/.local/state/cosmos/notes.json), a fixed
// path rather than `Quickshell.stateDir`: that one is hashed per *config path*,
// so running this shell by path instead of by name would quietly hand it a
// different, empty notepad.
Singleton {
    id: root

    // Each note is { id, text, color, created, updated }. A plain array of
    // plain objects for the reason TasksService keeps one: the whole list is
    // rewritten on every change anyway — that is what persisting it means — and
    // an array is what JSON.stringify takes.
    property var notes: []

    readonly property int count: root.notes.length

    // What the page's first line says. Here rather than in the view because the
    // IPC reports the same sentence, and two copies of it would drift.
    readonly property string summary: {
        if (root.count === 0)
            return "No notes yet";

        return root.count === 1 ? "One note" : root.count + " notes";
    }

    // The default colour: the first in `Config.noteColors`, so changing the
    // palette changes what a new note wears without touching this.
    readonly property string defaultColor: Config.noteColors[0] ?? "plain"

    // A token name to the colour it stands for. Here and not in the view
    // because the pill, the card and the editor's swatch row all want the same
    // answer, and because the names are the *theme's* accents — a hex in a
    // delegate would be the one thing in this panel that did not follow a
    // theme change (see ThemeService).
    function colorFor(name: string): color {
        switch (String(name ?? "")) {
        case "amber": return Config.amberColor;
        case "green": return Config.greenColor;
        case "blue": return Config.blueColor;
        case "pink": return Config.pinkColor;
        case "purple": return Config.purpleColor;
        case "orange": return Config.orangeColor;
        case "teal": return Config.tealColor;
        case "sky": return Config.skyColor;
        }

        // "plain", and anything a hand-edited file invented. A note that is
        // just a note.
        return Config.foregroundColor;
    }

    // ---- reading the list ---------------------------------------------------

    function note(noteId: int): var {
        for (const item of root.notes) {
            if (item.id === noteId)
                return item;
        }

        return null;
    }

    function has(noteId: int): bool {
        return root.note(noteId) !== null;
    }

    // The first line of a note, for a card's own heading and for anywhere that
    // needs to name one in a sentence. "Untitled" rather than "" so a note that
    // is only a colour still has something to be referred to by.
    function title(noteId: int): string {
        const item = root.note(noteId);
        if (item === null)
            return "";

        const first = String(item.text).split("\n")[0].trim();
        return first === "" ? "Untitled" : first;
    }

    // ---- changing the list ---------------------------------------------------
    //
    // Every one of these rebuilds the array rather than mutating it: a QML
    // binding on `notes` only re-evaluates when the property is *assigned*, so
    // pushing into the existing array would change the notepad without redrawing
    // it — the classic silent half-update.

    // Creates an empty note and answers its id, which the page then opens the
    // editor on. Unsaved-draft-free by construction (see the note at the top).
    function add(color: string): int {
        const id = root.nextId();
        const next = root.notes.slice();
        const now = Date.now();

        // Newest first. A notepad you add to while looking at it should show
        // what you just made without scrolling to find it.
        next.unshift({
            id: id,
            text: "",
            color: Config.noteColors.indexOf(String(color ?? "")) >= 0
                ? String(color) : root.defaultColor,
            created: now,
            updated: now
        });

        root.notes = next;
        root.save();
        return id;
    }

    // `noteId` and not `id`: inside a QML object's scope `id` is not an
    // ordinary identifier and a parameter called that does not shadow it the
    // way a parameter should — the trap TasksService.toggle() records.
    function setText(noteId: int, text: string): void {
        const line = String(text ?? "");

        root.notes = root.notes.map(item => item.id === noteId
            ? { id: item.id, text: line, color: item.color,
                created: item.created, updated: Date.now() }
            : item);

        root.save();
    }

    function setColor(noteId: int, color: string): void {
        const name = Config.noteColors.indexOf(String(color ?? "")) >= 0
            ? String(color) : root.defaultColor;

        root.notes = root.notes.map(item => item.id === noteId
            ? { id: item.id, text: item.text, color: name,
                created: item.created, updated: Date.now() }
            : item);

        root.save();
    }

    // One step along `Config.noteColors`, which is what the editor's swatch
    // does: six colours is a row you cycle rather than a menu you open.
    function cycleColor(noteId: int): void {
        const item = root.note(noteId);
        if (item === null)
            return;

        const at = Config.noteColors.indexOf(item.color);
        const next = Config.noteColors[(at + 1) % Config.noteColors.length];

        root.setColor(noteId, next);
    }

    function remove(noteId: int): void {
        root.notes = root.notes.filter(item => item.id !== noteId);
        root.save();
    }

    // Drop a note that was created and never written in. Called when the
    // editor closes, which is what keeps "add" from being a gesture that leaves
    // litter behind every time it is pressed by accident.
    //
    // Answers whether it removed anything, so the caller can tell a discard
    // from a save without comparing the list length itself.
    function tidy(noteId: int): bool {
        const item = root.note(noteId);

        if (item === null || String(item.text).trim() !== "")
            return false;

        root.remove(noteId);
        return true;
    }

    // One past the highest id in the list, so an id is never reused while the
    // list holds it. Derived rather than stored, for the reason TasksService
    // derives its own: a counter in the file would be a second thing to keep in
    // step with the array, and this is a list of tens.
    function nextId(): int {
        let top = 0;

        for (const item of root.notes)
            top = Math.max(top, item.id);

        return top + 1;
    }

    // ---- persistence ---------------------------------------------------------

    function save(): void {
        file.setText(JSON.stringify({ notes: root.notes }));
    }

    function load(): void {
        const text = file.text();

        if (!text || text.trim() === "") {
            root.notes = [];
            return;
        }

        try {
            const data = JSON.parse(text);
            const list = data && data.notes ? data.notes : [];

            // Every field is validated rather than trusted. This file is
            // written by us, but it is also a file on disk that anything could
            // have touched — and one bad row must not take the notepad with it.
            //
            // An empty `text` is kept here, unlike on the way in: a note
            // someone emptied by hand is still a note until it is closed, and
            // `tidy()` is the one place that decides otherwise.
            root.notes = list
                .filter(item => item && typeof item.text === "string")
                .map((item, index) => ({
                    id: typeof item.id === "number" ? item.id : index + 1,
                    text: String(item.text),
                    color: Config.noteColors.indexOf(String(item.color)) >= 0
                        ? String(item.color) : root.defaultColor,
                    created: typeof item.created === "number" ? item.created : 0,
                    updated: typeof item.updated === "number" ? item.updated : 0
                }));
        } catch (error) {
            console.warn("NotesService: " + Config.noteStatePath
                + " is not valid JSON, starting empty (" + error + ")");
            root.notes = [];
        }
    }

    // The directory is ours to create: FileView writes a file, not a tree, and
    // ~/.local/state/cosmos does not exist on a fresh machine. Idempotent, once
    // per session, before anything can be written.
    Component.onCompleted: {
        Quickshell.execDetached(["mkdir", "-p", Config.cosmosStateDir]);
        root.load();
    }

    // Parse whenever the file has (re)loaded, not only at startup —
    // `FileView.reload()` is asynchronous, so reading `text()` straight after
    // calling it answers from the copy already in hand (the trap TasksService
    // records at length).
    Connections {
        target: file

        function onLoaded() { root.load(); }

        // Deliberately no `onLoadFailed`. A file that has gone missing *after*
        // startup is not a reason to throw away the notes in memory — the next
        // change writes them back out, which is the recovery a notepad should
        // have.
    }

    FileView {
        id: file

        path: Config.noteStatePath

        // Read synchronously on the first `text()`, so the page draws the real
        // notepad rather than an empty one that fills in a frame later
        blockLoading: true

        // Rewritten whole on every change, so an interrupted write cannot leave
        // half a notepad behind
        atomicWrites: true

        // Nothing else writes it; watching would only cost a notification per
        // write of our own
        watchChanges: false

        // A first run has no file. That is the ordinary case, not an error
        // worth a line in the log.
        printErrors: false
    }

    IpcHandler {
        target: "notes"

        // quickshell ipc call notes write "remember the milk"
        //
        // Add-and-fill in one call, because `add` alone answers with an id and
        // a script would then have to make a second call to put anything in it.
        function write(text: string): int {
            const id = root.add(root.defaultColor);
            root.setText(id, String(text));
            return id;
        }

        function add(): int { return root.add(root.defaultColor); }
        function setText(noteId: int, text: string): void {
            root.setText(noteId, String(text));
        }
        function setColor(noteId: int, color: string): void {
            root.setColor(noteId, String(color));
        }
        function remove(noteId: int): void { root.remove(noteId); }

        // Re-read the file from disk. Asynchronous — the list is parsed when
        // the bytes arrive (see the Connections above), so a probe should look
        // at `state` a moment later rather than in the same breath.
        function reload(): void { file.reload(); }

        function state(): string {
            return JSON.stringify({
                count: root.count,
                summary: root.summary,
                colors: Config.noteColors,
                open: ClockPanelService.noteOpen,
                notes: root.notes
            });
        }
    }
}
