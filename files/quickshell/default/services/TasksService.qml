pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

import "../config"

// The clock panel's to-do list: add, mark, delete, and it is still there
// tomorrow.
//
// A service for the usual reason — the panel is destroyed whenever the island
// hides (DI-016) — and persisted for a different one: unlike a timer, a task is
// not a thing you are watching, it is a thing you wrote down. A list that
// emptied itself when the shell restarted would be a notepad that burns.
//
// **Written to a fixed path**, `Config.taskStatePath`
// (~/.local/state/cosmos/tasks.json), not to `Quickshell.stateDir`: that one is
// hashed per *config path*, so running this shell by path instead of by name
// would quietly hand it a different, empty list. And never into the config
// directory, which is a live-edited Nix checkout — state does not belong in
// something a rebuild overwrites.
//
// A missing file is the ordinary first run. A corrupt one is a bug somewhere
// else, and the only sane response is the same: start empty, say so in the log
// once, and let the next write lay down something valid. Refusing to start
// would lose the panel over a stray byte.
Singleton {
    id: root

    // Each task is { id, text, done, created }. A plain array of plain objects
    // rather than a ListModel, because the whole list is rewritten on every
    // change anyway (that is what persisting it means) and an array is what
    // JSON.stringify takes.
    property var tasks: []

    readonly property int count: root.tasks.length
    readonly property int doneCount: root.tasks.filter(task => task.done).length
    readonly property int openCount: root.count - root.doneCount

    // What the view's header says. Here rather than in the view because it is
    // the same sentence the IPC reports, and two copies of it would drift.
    readonly property string summary: {
        if (root.count === 0)
            return "Nothing on the list";

        if (root.openCount === 0)
            return "All " + root.count + " done";

        return root.openCount + " left of " + root.count;
    }

    // ---- changing the list ------------------------------------------------
    //
    // Every one of these rebuilds the array rather than mutating it in place: a
    // QML binding on `tasks` only re-evaluates when the property is *assigned*,
    // so pushing into the existing array would change the list without
    // redrawing it — the classic silent half-update.

    function add(text: string): bool {
        const line = String(text ?? "").trim();
        if (line === "")
            return false;

        const next = root.tasks.slice();

        // Newest first. A list you add to while looking at it should show what
        // you just typed without scrolling to find it.
        next.unshift({
            id: root.nextId(),
            text: line,
            done: false,
            created: Date.now()
        });

        root.tasks = next;
        root.save();
        return true;
    }

    // `taskId` and not `id`: inside a QML object's scope `id` is not an
    // ordinary identifier, and a parameter called that does not shadow it the
    // way a parameter should — `task.id === id` quietly compared against
    // something else and matched nothing, so toggling a task did precisely
    // nothing and said so in no log.
    function toggle(taskId: int): void {
        root.tasks = root.tasks.map(task => task.id === taskId
            ? { id: task.id, text: task.text, done: !task.done, created: task.created }
            : task);

        root.save();
    }

    function remove(taskId: int): void {
        root.tasks = root.tasks.filter(task => task.id !== taskId);
        root.save();
    }

    function clearDone(): void {
        root.tasks = root.tasks.filter(task => !task.done);
        root.save();
    }

    // One past the highest id in the list, so an id is never reused while the
    // list holds it. Derived rather than stored: a counter in the file would be
    // a second thing to keep in step with the array, and this is a list of
    // tens.
    function nextId(): int {
        let top = 0;

        for (const task of root.tasks)
            top = Math.max(top, task.id);

        return top + 1;
    }

    // ---- persistence ------------------------------------------------------

    function save(): void {
        file.setText(JSON.stringify({ tasks: root.tasks }));
    }

    function load(): void {
        const text = file.text();

        if (!text || text.trim() === "") {
            root.tasks = [];
            return;
        }

        try {
            const data = JSON.parse(text);
            const list = data && data.tasks ? data.tasks : [];

            // Every field is validated rather than trusted. This file is
            // written by us, but it is also a file on disk that anything could
            // have touched — and one bad row must not take the list with it.
            root.tasks = list
                .filter(task => task && typeof task.text === "string"
                    && task.text.trim() !== "")
                .map((task, index) => ({
                    id: typeof task.id === "number" ? task.id : index + 1,
                    text: String(task.text),
                    done: task.done === true,
                    created: typeof task.created === "number" ? task.created : 0
                }));
        } catch (error) {
            console.warn("TasksService: " + Config.taskStatePath
                + " is not valid JSON, starting empty (" + error + ")");
            root.tasks = [];
        }
    }

    // The directory is ours to create: FileView writes a file, not a tree, and
    // ~/.local/state/cosmos does not exist on a fresh machine. Idempotent, once
    // per session, before anything can be written.
    Component.onCompleted: {
        Quickshell.execDetached(["mkdir", "-p", Config.cosmosStateDir]);
        root.load();
    }

    // Parse whenever the file has (re)loaded, not only at startup.
    //
    // `FileView.reload()` is asynchronous: calling it and then reading
    // `text()` answers from the copy already in hand, which is how a probe
    // that edited the file by hand got the *previous* contents back — one call
    // behind, consistently. Reacting to the signal means there is exactly one
    // path from "the bytes arrived" to "the list is parsed", whether the bytes
    // came from startup or a reload.
    Connections {
        target: file

        function onLoaded() { root.load(); }

        // Deliberately no `onLoadFailed`. A file that has gone missing *after*
        // startup is not a reason to throw away the list in memory — the next
        // change writes it back out, which is the recovery a notepad should
        // have. A missing file at startup is the ordinary first run and lands
        // in load() through an empty `text()` instead.
    }

    FileView {
        id: file

        path: Config.taskStatePath

        // Read synchronously on the first `text()`, which is what makes
        // `load()` a complete read rather than the start of one — the list has
        // to be right the first time the panel draws it, not a frame later.
        blockLoading: true

        // Rewritten whole on every change, so an interrupted write must not be
        // able to leave half a list behind
        atomicWrites: true

        // Nothing else writes it; watching would only cost a notification per
        // write of our own
        watchChanges: false

        // A first run has no file. That is the ordinary case, not an error
        // worth a line in the log.
        printErrors: false
    }

    IpcHandler {
        target: "tasks"

        // quickshell ipc call tasks add "buy milk"
        function add(text: string): bool { return root.add(String(text)); }
        function toggle(taskId: int): void { root.toggle(taskId); }
        function remove(taskId: int): void { root.remove(taskId); }
        function clearDone(): void { root.clearDone(); }

        // Re-read the file from disk. Asynchronous — the list is parsed when
        // the bytes arrive (see the Connections above), so a probe should look
        // at `state` a moment later rather than in the same breath.
        function reload(): void { file.reload(); }

        function state(): string {
            return JSON.stringify({
                path: Config.taskStatePath,
                count: root.count,
                open: root.openCount,
                done: root.doneCount,
                summary: root.summary,
                tasks: root.tasks
            });
        }
    }
}
