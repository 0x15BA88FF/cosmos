pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Which keyboard layouts the session has, which one is live, and whether Caps
// Lock is on.
//
// All three come from the compositor, because there is no Wayland protocol that
// tells a client any of it — a lock surface has the keyboard and still cannot
// ask what keymap is on it, let alone change it. So this is compositor IPC, and
// it is the one place in the lock that knows which compositor it is running
// under. Everything above it reads `sources` / `activeIndex` / `capsLock`.
//
// The two differ in what they hand back. Hyprland reports the layout *codes*
// the session was configured with ("us,gh") plus an index; sway reports
// resolved names ("English (US)") plus an index. So `sources` is a list of
// whatever that compositor calls them, rendered as-is: inventing pretty names
// for Hyprland's codes would mean carrying an xkb name table in a lock screen.
Singleton {
    id: root

    readonly property bool hyprland: Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") !== ""
    readonly property bool sway: !root.hyprland && Quickshell.env("SWAYSOCK") !== ""

    // The layouts there are to choose from, in the order the compositor lists
    // them — which is the order their indices are in, and the indices are what
    // a switch is addressed by.
    property var sources: []

    property int activeIndex: 0

    // Only sway names its keyboards in a way a switch has to quote; Hyprland
    // takes the literal `all`, which is what this should be for a lock screen
    // anyway. Switching one of five keyboards and leaving the rest would mean
    // the layout depended on which device the next keystroke came from.
    property string device: "all"

    // Worth its own readout on a lock screen specifically: a password typed in
    // the wrong case is the one authentication failure with no feedback at all,
    // and the field shows dots, so nothing on screen would hint at why.
    //
    // Hyprland reports it per keyboard. Sway's `get_inputs` does not report it
    // at all, so this stays false there.
    property bool capsLock: false

    readonly property bool multiple: root.sources.length > 1

    readonly property string active:
        root.activeIndex >= 0 && root.activeIndex < root.sources.length
            ? String(root.sources[root.activeIndex])
            : ""

    function select(index: int) {
        if (index < 0 || index >= root.sources.length || index === root.activeIndex)
            return;

        // Moved here before the compositor has confirmed it. The poll below is
        // a second away and the pill would otherwise show the old layout for
        // most of that — on a screen whose whole job is to say which layout you
        // are about to type in, a readout that lags the switch is worse than
        // one that is briefly optimistic.
        root.activeIndex = index;

        if (root.hyprland) {
            Quickshell.execDetached([
                "hyprctl", "switchxkblayout", root.device, String(index)
            ]);
            return;
        }

        if (root.sway) {
            Quickshell.execDetached([
                "swaymsg", "input", root.device, "xkb_switch_layout", String(index)
            ]);
        }
    }

    function parse(text: string) {
        const raw = String(text || "").trim();
        if (raw === "")
            return;

        let data;
        try {
            data = JSON.parse(raw);
        } catch (e) {
            // A half-written or error reply, which is not worth a readout that
            // flickers to empty and back
            return;
        }

        if (root.hyprland) {
            root.parseHyprland(data);
            return;
        }

        root.parseSway(data);
    }

    function parseHyprland(data: var) {
        const keyboards = (data !== null && data.keyboards !== undefined)
            ? data.keyboards : [];
        if (keyboards.length === 0)
            return;

        // `main` is the keyboard the compositor routes to, and the one whose
        // active index a switch actually follows. Falling back to the first is
        // for the case where nothing claims it — better a layout read off the
        // wrong device than an empty pill.
        let keyboard = null;
        for (let i = 0; i < keyboards.length; i++) {
            if (keyboards[i].main === true) {
                keyboard = keyboards[i];
                break;
            }
        }
        if (keyboard === null)
            keyboard = keyboards[0];

        // Upper-cased for display. Hyprland hands back the xkb codes the
        // session was configured with ("us", "gh"), and a lower-case "us" in a
        // pill reads as a truncated word rather than as a layout — while sway,
        // which resolves them to "English (US)", is left alone. Case does not
        // touch the positions, and positions are what `select` addresses.
        const codes = String(keyboard.layout || "")
            .split(",")
            .map(code => code.trim().toUpperCase())
            .filter(code => code !== "");

        root.sources = codes;
        root.activeIndex = keyboard.active_layout_index || 0;
        root.device = "all";

        // Any keyboard, not the main one: the lit lamp is on the physical
        // keyboard being typed on, and on this machine the one marked `main` is
        // a remapper's virtual device sitting behind it.
        let caps = false;
        for (let i = 0; i < keyboards.length; i++) {
            if (keyboards[i].capsLock === true) {
                caps = true;
                break;
            }
        }
        root.capsLock = caps;
    }

    function parseSway(data: var) {
        const inputs = (data !== null && data.length !== undefined) ? data : [];

        for (let i = 0; i < inputs.length; i++) {
            const input = inputs[i];
            if (input.type !== "keyboard" || input.xkb_layout_names === undefined)
                continue;

            root.sources = input.xkb_layout_names;
            root.activeIndex = input.xkb_active_layout_index || 0;
            root.device = String(input.identifier || "*");
            return;
        }
    }

    Process {
        id: scan

        command: root.hyprland ? ["hyprctl", "-j", "devices"]
            : root.sway ? ["swaymsg", "-r", "-t", "get_inputs"]
            : []

        stdout: StdioCollector {
            onStreamFinished: root.parse(text)
        }
    }

    // Polled, because neither compositor has an event for Caps Lock and the
    // layout can still be changed by a session keybind while the lock is up.
    // A second is what the island's own keyboard readout uses, and a lamp that
    // lights within a second of the key reads as immediate.
    Timer {
        interval: 1000
        running: root.hyprland || root.sway
        repeat: true
        triggeredOnStart: true

        onTriggered: if (!scan.running)
            scan.running = true
    }
}
