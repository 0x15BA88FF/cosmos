pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

import "../config"

// Reading the action catalogue: looking a node up, listing a group, and
// performing one by name.
//
// Split from ActionsCatalog deliberately. The catalogue is *what exists* and is
// the file a person edits; this is *what running one means*, and is the file
// nobody should need to touch to add an action. Keeping them apart also keeps
// the dependency acyclic — the catalogue reads ToolsService to decide what is
// usable, and nothing reads the catalogue except this.
//
// Where an action is *shown* is not here either. The island has no actions view
// any more: the control centre draws the catalogue, its tiles hold the actions
// with state and its strips hold the groups behind them, and which group is
// expanded is ControlService's (`ControlService.group`) along with the rest of
// that panel's session state.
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

    // ---- a group's children ----------------------------------------------

    // What a strip draws: the children of one group, in catalogue order, minus
    // the ones that have asked not to be drawn.
    //
    // Reading `shown` here is what makes the answer re-evaluate when a node
    // hides itself — the audio group swapping Start for Stop is exactly that,
    // and it works because nodes are QObjects whose property reads a binding
    // can track. `onRow` is the other filter: a node the panel draws some other
    // way (a recording's own start/stop, which is its tile) keeps its id and
    // stays runnable by name, it just has no second copy inside its own group.
    // See IslandAction.onRow.
    //
    // A function rather than a property, because there is no longer one group
    // "on screen": the power section and a tile's options strip can each ask
    // for a different one, and ControlView holds which.
    function groupNodes(actionId: string): var {
        // "" is the catalogue root, which matches `mainRow`. Nothing draws the
        // root any more — that was the actions row — so the empty id means
        // "nothing is expanded" rather than "draw everything".
        if (String(actionId ?? "") === "")
            return [];

        const group = root.node(actionId);
        if (group === null)
            return [];

        return group.nodes.filter(action => action.shown && action.onRow);
    }

    // ---- performing ------------------------------------------------------

    // Activate a node, whatever kind it is: a group expands in the control
    // centre, everything else runs. One entry point, because a strip, the
    // keyboard, the launcher and the IPC must not each decide what a click
    // means.
    //
    // `interact()` happens here, once. Every handler in the old ActionsView
    // called it by hand, and forgetting it was a silent bug — the island would
    // keep its idle countdown running and hide itself mid-interaction.
    function activate(action): void {
        if (action === null || !action.shown)
            return;

        IslandService.interact();

        if (action.kind === "submenu") {
            IslandService.openActions(action.actionId);
            return;
        }

        root.perform(action);
    }

    // Running a node, with the one thing a node cannot do for itself.
    //
    // An action marked `dismiss` hides the island *and waits for it to
    // actually go* before running. The waiting is the point: `takeScreenshot`
    // spawns `grim` immediately, the island fades over `durationStandard`,
    // and a screenshot fired on the same tick catches the panel mid-fade —
    // so hiding without waiting would look like the fix had not worked.
    //
    // Only the dismissing actions pay the delay, and only when the island is
    // actually up: the same action from a keybind with nothing on screen runs
    // straight through.
    function perform(action): void {
        if (action === null)
            return;

        if (!action.dismiss || !IslandService.shown) {
            action.perform();
            return;
        }

        IslandService.hide();
        settle.pending = action;
        settle.restart();
    }

    // The gap between asking the island to go and it being gone. A little
    // past the fade, because the compositor still has to present the frame
    // that does not contain it.
    Timer {
        id: settle

        property var pending: null

        interval: Config.durationStandard + 80
        repeat: false

        onTriggered: {
            const action = settle.pending;
            settle.pending = null;

            if (action !== null)
                action.perform();
        }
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

        root.perform(action);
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

            // An option of an action is not an action — see
            // IslandAction.listed. It stays runnable by id; it is simply not
            // something the launcher offers.
            if (!action.listed)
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
                keywords: action.keywords,
                group: group,
                ready: action.ready
            });
        }
    }

    // Case-insensitive match over the action's own name, its group, its id
    // and its keywords, so "reboot" and "power" both find the reboot action
    // and "dictate" finds one labelled "Speech to text". Substring rather than
    // fuzzy, matching what LauncherService.matchApps does for applications.
    function match(query: string): var {
        const needle = String(query ?? "").trim().toLowerCase();

        if (needle === "")
            return root.actions;

        return root.actions.filter(action =>
            action.label.toLowerCase().includes(needle)
                || action.group.toLowerCase().includes(needle)
                || action.actionId.toLowerCase().includes(needle)
                || action.keywords.toLowerCase().includes(needle));
    }

    IpcHandler {
        target: "actions"

        // quickshell ipc call actions run power.reboot
        //
        // One handler for every action in the catalogue, rather than a
        // per-service IPC for each — which is what made a keybind for an action
        // expensive before: it needed a service to expose it first.
        function run(actionId: string): bool { return root.run(actionId); }

        // Open the control centre with a group expanded:
        // `ipc call actions open capture.video`
        function open(actionId: string): void {
            IslandService.openActions(String(actionId ?? ""));
        }

        function close(): void { ControlService.closeGroup(); }

        // Every runnable id, one per line — what a keybind author needs.
        function list(): string {
            return root.actions.map(action => action.actionId).join("\n");
        }

        function state(): string {
            return JSON.stringify({
                // Which group the control centre has expanded, and what that
                // strip is drawing. "" is "none open", which is the resting
                // state now that there is no row standing open behind
                // everything.
                group: ControlService.group,
                rows: root.groupNodes(ControlService.group)
                    .map(action => action.actionId),
                unready: root.actions
                    .filter(action => !action.ready)
                    .map(action => action.actionId)
            });
        }
    }
}
