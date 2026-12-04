pragma Singleton

import Quickshell
import Quickshell.Hyprland
import QtQuick

Singleton {
    id: root

    // Workspace groups keyed by monitor, in first-appearance order, with
    // special workspaces before regular ones inside each group
    readonly property var monitorGroups: root.computeMonitorGroups()

    // Flat row list for the workspaces view: a small divider between
    // consecutive monitor groups, a monitor label row per group (multi-
    // monitor only), then that group's workspace rows. Workspace rows carry
    // the display label so Hyprland's data shapes stay in this file.
    readonly property var workspaceRows: root.computeWorkspaceRows()

    // Special workspaces are overlays: showing one does not change the
    // focused workspace, so Hyprland announces them via activespecial
    // events ("special:scratchpad,eDP-1" / "-98,special:scratchpad,eDP-1",
    // empty when closed). Track which special is active per monitor so the
    // view can highlight them.
    property var activeSpecials: ({})

    Connections {
        target: Hyprland

        function onRawEvent(event) {
            if (event.name !== "activespecial" && event.name !== "activespecialv2")
                return;

            // v1 data: "<special>,<monitor>"; v2 data: "<id>,<special>,<monitor>"
            const parts = String(event.data).split(",");
            const special = event.name === "activespecial" ? (parts[0] || "") : (parts[1] || "");
            const monitor = event.name === "activespecial" ? (parts[1] || "") : (parts[2] || "");

            const map = Object.assign({}, root.activeSpecials);
            map[monitor] = special;
            root.activeSpecials = map;
        }
    }

    // Whether a workspace should be highlighted as active: regular
    // workspaces follow the focused workspace; special workspaces are
    // active when their monitor is currently showing them
    function isActive(w) {
        if (!w) return false;
        const monitor = root.monitorName(w);
        if (root.isSpecial(w)) {
            if (monitor)
                return root.activeSpecials[monitor] === w.name;
            // Some sources leave the workspace's monitor unset; fall back to
            // matching the name across monitors
            for (const m in root.activeSpecials) {
                if (root.activeSpecials[m] === w.name)
                    return true;
            }
            return false;
        }
        // Hyprland keeps the workspace under a special workspace focused
        // while the special is open as an overlay; only the special shows
        // the active state while it covers this monitor
        if (root.hasActiveSpecialOn(monitor))
            return false;
        return !!w.focused;
    }

    function hasActiveSpecialOn(monitor) {
        for (const m in root.activeSpecials) {
            const special = root.activeSpecials[m];
            if (special && (!monitor || m === monitor))
                return true;
        }
        return false;
    }

    function isSpecial(w) {
        if (!w) return false;
        const name = w.name ? w.name : "";
        return name === "special" || name.indexOf("special:") === 0;
    }

    function isCritical(w) {
        if (!w) return false;
        return !!w.urgent;
    }

    function isEmpty(w) {
        if (!w) return true;
        const toplevels = w.toplevels ? (w.toplevels.values ? w.toplevels.values : []) : [];
        return toplevels.length === 0;
    }

    // Workspace monitor names come back either as a string or as a monitor
    // object depending on the source, so normalise both shapes
    function monitorName(w) {
        const rawMonitor = w && w.monitor ? w.monitor : "";
        if (typeof rawMonitor === "string") return rawMonitor;
        return rawMonitor.name ? rawMonitor.name : "";
    }

    // Indicator label for a workspace: first character for special
    // workspaces, the id number for regular ones
    function label(w) {
        if (root.isSpecial(w)) {
            const name = w.name ? w.name : "";
            return name.length > 0 ? name.charAt(0) : "?";
        }
        return String(w.id);
    }

    // Human-readable tooltip for a workspace indicator: friendly workspace
    // name plus its current state (active/urgent, window count or empty)
    function tooltip(w) {
        if (!w) return "";

        let name;
        if (root.isSpecial(w)) {
            // "special:scratchpad" -> "Special: scratchpad"
            const special = w.name.indexOf("special:") === 0
                ? w.name.slice("special:".length) : w.name;
            name = special.length > 0 ? "Special: " + special : "Special workspace";
        } else {
            name = "Workspace " + w.id;
        }

        const parts = [name];

        if (root.isCritical(w)) {
            parts.push("urgent");
        } else if (root.isActive(w)) {
            parts.push("active");
        }

        if (root.isEmpty(w)) {
            if (!root.isActive(w))
                parts.push("empty");
        } else {
            const count = w.toplevels.values.length;
            parts.push(count === 1 ? "1 window" : count + " windows");
        }

        return parts.join(" · ");
    }

    function computeMonitorGroups() {
        // Hyprland's workspace list is a read-only container: copy it into
        // a fresh array before sorting
        const list = [...Hyprland.workspaces.values].sort((a, b) => a.id - b.id);

        const groups = [];
        const byMonitor = {};
        const order = [];

        for (let i = 0; i < list.length; i++) {
            const w = list[i];
            const monitor = root.monitorName(w);
            if (!byMonitor[monitor]) {
                byMonitor[monitor] = [];
                order.push(monitor);
            }
            byMonitor[monitor].push(w);
        }

        for (let g = 0; g < order.length; g++) {
            const workspaces = byMonitor[order[g]];
            const specials = [];
            const regulars = [];
            for (let i = 0; i < workspaces.length; i++) {
                if (root.isSpecial(workspaces[i])) {
                    specials.push(workspaces[i]);
                } else {
                    regulars.push(workspaces[i]);
                }
            }
            groups.push({ monitor: order[g], workspaces: specials.concat(regulars) });
        }

        return groups;
    }

    function computeWorkspaceRows() {
        const rows = [];
        const groups = root.monitorGroups;

        for (let g = 0; g < groups.length; g++) {
            const group = groups[g];
            if (g > 0) {
                // Small vertical divider between consecutive monitor groups
                rows.push({ type: "divider", monitor: null, workspace: null });
            }
            if (groups.length > 1) {
                rows.push({ type: "monitor", monitor: group.monitor, workspace: null });
            }
            const ws = group.workspaces;
            for (let i = 0; i < ws.length; i++) {
                rows.push({ type: "workspace", workspace: ws[i], label: root.label(ws[i]) });
            }
        }

        return rows;
    }

    // Whether any workspace currently holds a critical (urgent) window
    function hasCritical() {
        const workspaces = Hyprland.workspaces.values;
        for (let i = 0; i < workspaces.length; i++) {
            if (root.isCritical(workspaces[i])) {
                return true;
            }
        }
        return false;
    }
}
