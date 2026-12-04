pragma Singleton

import Quickshell
import Quickshell.Hyprland
import QtQuick

// Open windows, for the launcher's windows mode.
//
// Hyprland owns this list, so nothing is cached here beyond asking it to
// refresh. `Hyprland.toplevels` is populated lazily — it is empty until
// something calls refreshToplevels() — so the launcher asks on entering the
// mode, and again on the compositor events that change it.
Singleton {
    id: root

    function refresh() {
        Hyprland.refreshToplevels();
    }

    // Windows, most-recently-focused first.
    //
    // `focusHistoryID` is Hyprland's own ordering: 0 is the focused window, 1
    // the one before it, and so on. That is the right order for a switcher —
    // the window you want next is nearly always the one you were just in — and
    // it is the compositor's live state rather than any history this shell
    // keeps.
    //
    // The focused window itself is dropped: "switch to the window you are
    // already in" is never the answer, and it would otherwise always sit at
    // the top of the list.
    readonly property var windows: {
        const out = [];
        const toplevels = Hyprland.toplevels.values;

        for (let i = 0; i < toplevels.length; i++) {
            const toplevel = toplevels[i];
            const raw = toplevel.lastIpcObject ?? {};

            const order = raw.focusHistoryID ?? 9999;
            if (order === 0)
                continue;

            out.push({
                address: String(toplevel.address ?? ""),
                title: String(toplevel.title ?? ""),
                // `class` is only on the raw IPC object; HyprlandToplevel
                // itself exposes title, address, workspace and monitor but no
                // app id
                appClass: String(raw.class ?? ""),
                workspace: toplevel.workspace ? String(toplevel.workspace.name ?? "") : "",
                urgent: toplevel.urgent === true,
                order: order
            });
        }

        out.sort((a, b) => a.order - b.order);
        return out;
    }

    // Title first, then the app class, so both "the thing I am reading" and
    // "that browser" find the window
    function search(query, limit) {
        const needle = String(query ?? "").toLowerCase().trim();
        const max = limit ?? 24;
        const out = [];
        const all = root.windows;

        for (let i = 0; i < all.length && out.length < max; i++) {
            const window = all[i];
            if (needle === ""
                || window.title.toLowerCase().indexOf(needle) >= 0
                || window.appClass.toLowerCase().indexOf(needle) >= 0
                || window.workspace.toLowerCase() === needle)
                out.push(window);
        }

        return out;
    }

    // Focus a window by address. Hyprland wants it 0x-prefixed; the toplevel
    // reports it bare.
    function focus(address) {
        const value = String(address ?? "");
        if (value === "")
            return;

        Hyprland.dispatch("focuswindow address:0x" + value);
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
