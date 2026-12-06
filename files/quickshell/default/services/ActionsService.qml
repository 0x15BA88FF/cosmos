pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Reading the action catalogue: which node is on screen, which rows it has,
// and performing one by name.
//
// Split from ActionsCatalog deliberately. The catalogue is *what exists* and is
// the file a person edits; this is *what is open and what running one means*,
// and is the file nobody should need to touch to add an action. Keeping them
// apart also keeps the dependency acyclic — the catalogue reads ToolsService to
// decide what is usable, and nothing reads the catalogue except this.
//
// Where the island *is* in the tree is not here either: that lives in
// IslandService.actionsPath, with the rest of the back stack, because backing
// out of a submenu is the same gesture as backing out of every other surface
// and the refactor plan is explicit that there is one implementation of it.
Singleton {
    id: root

    // ---- lookup ----------------------------------------------------------

    // Find a node by its dotted id. Depth-first over a tree of a few dozen
    // nodes, so there is no index to keep in step with the catalogue.
    function node(actionId: string): var {
        return root.search(ActionsCatalog.tree, String(actionId ?? ""));
    }

    function search(from, actionId) {
        if (from === null)
            return null;

        if (from.actionId === actionId)
            return from;

        for (const child of from.nodes) {
            const found = root.search(child, actionId);
            if (found !== null)
                return found;
        }

        return null;
    }

    // ---- paths -----------------------------------------------------------

    // A node's ancestors, outermost first, read straight off its dotted id:
    // "capture.screenshot.region" hangs off "capture.screenshot", which hangs
    // off "capture".
    //
    // This is why the dotted id has to mirror the tree (see IslandAction): the
    // island's navigation path is derived from it rather than maintained
    // alongside it. The alternative was IslandService.parentSub — a two-entry
    // parent map, hand-written, that existed purely because the open submenu
    // was a flat string with no way to say what it hung off, and that would
    // have needed a third entry for every submenu added from here on.
    function ancestors(actionId: string): var {
        const parts = String(actionId ?? "").split(".");
        const out = [];

        for (let i = 1; i < parts.length; i++)
            out.push(parts.slice(0, i).join("."));

        return out;
    }

    // The full path that has a node open: its ancestors, then itself. Entering
    // a submenu from the IPC therefore lands with the levels above it already
    // on the path, so backing out of it retraces the route it would have taken
    // if it had been clicked into.
    function pathTo(actionId: string): var {
        const id = String(actionId ?? "");

        if (id === "")
            return [];

        return root.ancestors(id).concat([id]);
    }

    // ---- what is on screen -----------------------------------------------

    // A running recording takes the island to that recording's row, so the
    // stop button stays reachable from wherever the user was.
    //
    // The island's view axis calls these "video" and "audio" (ViewSlot and
    // IslandModule.keyboardContext both match on those names), while the
    // catalogue addresses them as nodes. This is the whole of the translation,
    // and it replaces IslandService.parentSub — a hardcoded parent map that
    // existed only because the submenu was a flat string and could not say what
    // it hung off.
    function recordingNode(name: string): string {
        if (name === "video")
            return "capture.video";
        if (name === "audio")
            return "audio";
        return "";
    }

    // The node whose children the row is drawing.
    readonly property var currentNode: {
        if (IslandService.recordingView !== "") {
            const recording = root.node(root.recordingNode(IslandService.recordingView));
            if (recording !== null)
                return recording;
        }

        const path = IslandService.actionsPath;

        if (path.length > 0) {
            const open = root.node(path[path.length - 1]);

            // A path naming a node that no longer exists (an action deleted
            // while its submenu was open, which hot-reloading does) falls back
            // to the main row rather than drawing nothing.
            if (open !== null)
                return open;
        }

        return ActionsCatalog.tree;
    }

    // The rows to draw, in order, minus the ones that have asked not to be
    // there. Reading `shown` here is what makes this list re-evaluate when a
    // node hides itself — the audio row swapping start for stop and pause is
    // exactly that, and it works because nodes are QObjects whose property
    // reads a binding can track.
    //
    // `onRow` is the other filter, and only this list applies it: a node the
    // control centre has taken over keeps its id and stays runnable by name,
    // it just has no second copy on the row. See IslandAction.onRow.
    readonly property var rows:
        root.currentNode.nodes.filter(action => action.shown && action.onRow)

    readonly property bool atRoot:
        IslandService.actionsPath.length === 0
            && IslandService.recordingView === ""

    // ---- performing ------------------------------------------------------

    // Activate a node, whatever kind it is: a submenu opens, everything else
    // runs. One entry point, because the row, the keyboard, the launcher and
    // the IPC must not each decide what a click means.
    //
    // `interact()` happens here, once. Every handler in the old ActionsView
    // called it by hand, and forgetting it was a silent bug — the island would
    // keep its idle countdown running and hide itself mid-interaction.
    function activate(action): void {
        if (action === null || !action.shown)
            return;

        IslandService.interact();

        if (action.kind === "submenu") {
            IslandService.enterActions(action.actionId);
            return;
        }

        action.perform();
    }

    // Run an action by id from anywhere — a launcher row, a keybind, a script.
    //
    // Returns whether anything happened. False covers an id that does not
    // exist, a submenu (which is not something you can run), and an action that
    // is not ready or not shown. A caller can therefore act on the answer: the
    // launcher only closes itself when the action it picked actually ran.
    function run(actionId: string): bool {
        const action = root.node(actionId);

        if (action === null || !action.runnable || !action.ready || !action.shown)
            return false;

        action.perform();
        return true;
    }

    // ---- the flat list, for the launcher ---------------------------------

    // Every runnable action, depth-first, with the group it came from. This is
    // what the launcher's actions mode lists: the tree is how the island
    // presents them, a flat searchable list is how typing presents them, and
    // neither needs its own copy of the actions themselves.
    readonly property var actions: {
        const out = [];
        root.flatten(ActionsCatalog.tree, "", out);
        return out;
    }

    function flatten(from, group, out) {
        for (const action of from.nodes) {
            if (!action.shown)
                continue;

            if (action.kind === "submenu") {
                // A submenu's label is the group its children are listed
                // under, so the launcher can show "Power · Reboot" without the
                // catalogue repeating the group in every child's label.
                root.flatten(action, action.label, out);
                continue;
            }

            if (!action.runnable)
                continue;

            out.push({
                actionId: action.actionId,
                label: action.label !== "" ? action.label : action.actionId,
                icon: action.icon,
                hint: action.hint,
                group: group,
                ready: action.ready
            });
        }
    }

    // Case-insensitive match over the action's own name and its group, so
    // "reboot" and "power" both find the reboot action. Substring rather than
    // fuzzy, matching what LauncherService.matchApps does for applications.
    function match(query: string): var {
        const needle = String(query ?? "").trim().toLowerCase();

        if (needle === "")
            return root.actions;

        return root.actions.filter(action =>
            action.label.toLowerCase().includes(needle)
                || action.group.toLowerCase().includes(needle)
                || action.actionId.toLowerCase().includes(needle));
    }

    IpcHandler {
        target: "actions"

        // quickshell ipc call actions run power.reboot
        //
        // One handler for every action in the catalogue, rather than a
        // per-service IPC for each — which is what made a keybind for an action
        // expensive before: it needed a service to expose it first.
        function run(actionId: string): bool { return root.run(actionId); }

        // Open the island on a submenu: `ipc call actions open capture.video`
        function open(actionId: string): void {
            IslandService.openActionsView(String(actionId ?? ""));
        }

        function close(): void { IslandService.resetActions(); }

        // Every runnable id, one per line — what a keybind author needs.
        function list(): string {
            return root.actions.map(action => action.actionId).join("\n");
        }

        function state(): string {
            return JSON.stringify({
                path: IslandService.actionsPath,
                current: root.currentNode.actionId,
                rows: root.rows.map(action => action.actionId),
                unready: root.actions
                    .filter(action => !action.ready)
                    .map(action => action.actionId)
            });
        }
    }
}
