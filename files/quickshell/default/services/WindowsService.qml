pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick

// Open windows, for the launcher's windows mode.
//
// The list comes from `hyprctl clients -j` rather than from
// `Hyprland.toplevels`, and that is not the obvious choice, so: the model is
// not reliable for *membership* here. Measured on a live session — Hyprland
// reported 5 windows while `Hyprland.toplevels.values` held 29, every one of
// them a window that had been closed earlier in the session. Refreshing does
// not prune them (a fresh Quickshell process sees the correct 5, and repeated
// refreshToplevels() calls add no duplicates, so it accumulates rather than
// double-counts). A window switcher offering two dozen dead windows is worse
// than no switcher, so the authoritative source wins.
//
// The cost is one process per entry into the mode, which is the same deal
// CommandService and ClipboardService already take, and the same order of work
// as the refresh it replaces.
//
// `Hyprland` is still imported: dispatching focus goes through it.
Singleton {
    id: root

    // { address, title, appClass, workspace, order } most-recently-focused
    // first. `order` is Hyprland's focusHistoryID: 0 is the focused window, 1
    // the one before it. That is the right order for a switcher — the window
    // you want next is nearly always the one you were just in — and it is the
    // compositor's live state rather than any history this shell keeps.
    property var windows: []

    property bool loaded: false

    function refresh() {
        if (clients.running)
            return;

        clients.running = true;
    }

    // Title first, then the app class, so both "the thing I am reading" and
    // "that browser" find the window. An exact workspace name matches too.
    function search(query, limit) {
        const needle = String(query ?? "").toLowerCase().trim();
        const max = limit ?? 24;
        const out = [];

        for (let i = 0; i < root.windows.length && out.length < max; i++) {
            const window = root.windows[i];
            if (needle === ""
                || window.title.toLowerCase().indexOf(needle) >= 0
                || window.appClass.toLowerCase().indexOf(needle) >= 0
                || window.workspace.toLowerCase() === needle)
                out.push(window);
        }

        return out;
    }

    // Focus a window by address.
    //
    // This Hyprland is configured in Lua, and `Hyprland.dispatch()` hands its
    // argument to the Lua engine — Quickshell wraps it as
    // `return hl.dispatch(<your string>)`. So the classic dispatcher string
    // does *not* work: "focuswindow address:0x..." is parsed as Lua and dies
    // at `')' expected near 'address'`. Measured; it is the Lua API or nothing
    // here.
    //
    // `hl.dsp.focus` accepts one of direction, monitor, window, urgent_or_last
    // or last (it says so when given anything else), and `window` wants a
    // window object or a selector *string* — a `{ match = ... }` table is
    // rejected.
    //
    // `hyprctl clients` already reports addresses 0x-prefixed, so the selector
    // only needs the `address:` key in front — unlike HyprlandToplevel, which
    // reports them bare.
    function focus(address) {
        const value = String(address ?? "");
        if (value === "")
            return;

        Hyprland.dispatch("hl.dsp.focus({ window = \"address:" + value + "\" })");
    }

    // Close a window from the switcher, which is the switcher's other obvious
    // verb: the list is already the one place every window is named, and
    // finding something in order to get rid of it is finding it all the same.
    //
    // `hl.dsp.window.close` is the Lua dispatcher the keybind for Super+Q
    // uses, given the same `window` selector `focus` takes above — with no
    // selector it closes the *active* window, which from a launcher row would
    // be the wrong window every time.
    //
    // It asks the window to close, as the keybind does. A client that wants to
    // put up "save your work?" gets to; this is not a kill.
    function close(address) {
        const value = String(address ?? "");
        if (value === "")
            return;

        Hyprland.dispatch(
            "hl.dsp.window.close({ window = \"address:" + value + "\" })");

        // The list is Hyprland's state, not ours, and it has just changed —
        // but the close is asynchronous and the client may still be deciding.
        // Re-read shortly, rather than dropping the row here and being wrong
        // when a dialog keeps the window alive.
        settle.restart();
    }

    Timer {
        id: settle

        interval: 250
        onTriggered: root.refresh()
    }

    // The desktop entry whose id or name matches a window's app class, so a
    // window row can show the application's own icon instead of a generic one.
    // Hyprland classes and desktop entry ids agree often enough to be worth
    // trying and disagree often enough that this has to fail softly.
    function entryForClass(appClass) {
        const needle = String(appClass ?? "").toLowerCase();
        if (needle === "")
            return null;

        const entries = DesktopEntries.applications.values;

        for (let i = 0; i < entries.length; i++) {
            if (String(entries[i].id ?? "").toLowerCase() === needle)
                return entries[i];
        }

        // Reverse-DNS ids: a "helium" class against "net.example.Helium"
        for (let i = 0; i < entries.length; i++) {
            const id = String(entries[i].id ?? "").toLowerCase();
            if (id.endsWith("." + needle))
                return entries[i];
        }

        for (let i = 0; i < entries.length; i++) {
            if (String(entries[i].name ?? "").toLowerCase() === needle)
                return entries[i];
        }

        return null;
    }

    Process {
        id: clients

        command: ["hyprctl", "clients", "-j"]

        stdout: StdioCollector {
            onStreamFinished: {
                let list = [];
                try {
                    list = JSON.parse(String(text || "[]"));
                } catch (error) {
                    // A malformed reply leaves the previous list alone rather
                    // than emptying the switcher
                    root.loaded = true;
                    return;
                }

                const out = [];

                for (let i = 0; i < list.length; i++) {
                    const client = list[i];

                    // Unmapped clients are not on screen to switch to
                    if (client.mapped === false)
                        continue;

                    const order = client.focusHistoryID ?? 9999;

                    // The focused window itself: "switch to where you already
                    // are" is never the answer, and it would otherwise always
                    // sit at the top of the list
                    if (order === 0)
                        continue;

                    const address = String(client.address ?? "");
                    if (address === "")
                        continue;

                    out.push({
                        address: address,
                        title: String(client.title ?? ""),
                        appClass: String(client.class ?? ""),
                        workspace: client.workspace
                            ? String(client.workspace.name ?? "") : "",
                        order: order
                    });
                }

                out.sort((a, b) => a.order - b.order);

                root.windows = out;
                root.loaded = true;
            }
        }
    }

    // Hyprland announces window changes on its event socket; keep the list
    // current while the launcher is showing it rather than only on entry
    Connections {
        target: Hyprland

        function onRawEvent(event) {
            if (!IslandService.launcherOpen || LauncherService.mode !== "windows")
                return;

            const name = String(event.name ?? "");
            if (name === "openwindow" || name === "closewindow"
                || name === "windowtitle" || name === "windowtitlev2"
                || name === "activewindow" || name === "activewindowv2"
                || name === "movewindow" || name === "movewindowv2")
                root.refresh();
        }
    }
}
