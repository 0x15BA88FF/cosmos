import QtQuick
import QtQuick.Layouts
import Quickshell.Hyprland
import Quickshell.Io

import "../../../config"
import "../../../services"
import "../../common"

// The attention-needed alert: a pill for a window that was already open
// and then genuinely asks for attention (Hyprland's urgent flag — a call,
// a chat mention, a break-critical app).
//
// Hyprland also emits `urgent` for windows that arrive with the hint set
// during startup, which popped the card every time such a window opened.
// This view therefore works off state instead of that one event: it keeps a
// baseline of every window it has seen, and only treats a window as an
// event when it was already known, is still urgent after a short settle,
// and is not the focused window. A window first seen with the flag set is
// recorded as-is and never announces itself
Item {
    id: root

    // The window currently holding the critical flag; empty when none does
    property string criticalAddress: ""

    // The flagged window's title, read from Hyprland's toplevel table
    property string criticalTitle: "Window"

    // Addresses of windows seen in an earlier pass, plus their urgent state
    // then. Newly appearing windows are seeded, never announced
    property var known: ([])
    property var urgentState: ({})

    // Tracked from activewindow so a window you are looking at never
    // demands attention
    property string focusedAddress: ""

    // Demo override for the window list, driven over IPC below
    property var simulatedWindows: null

    function currentWindows() {
        return root.simulatedWindows !== null
            ? root.simulatedWindows
            : (Hyprland.toplevels.values || []);
    }

    function titleFor(address, windows) {
        const list = windows || [];
        for (let i = 0; i < list.length; i++) {
            const window = list[i];
            if (window.address === address)
                return window.title || "Window";
        }

        return "Window";
    }

    function hold(address, windows) {
        if (!address)
            return;

        // A repeat of the same address is the same alert, just refreshed
        if (root.criticalAddress === address)
            return;

        root.criticalAddress = address;
        root.criticalTitle = root.titleFor(address, windows);
        AlertService.push("critical-window");
    }

    function release() {
        if (root.criticalAddress === "")
            return;

        root.criticalAddress = "";
        root.criticalTitle = "Window";
        AlertService.beginClose("critical-window");
    }

    // One pass over the window list. Everything is decided from the current
    // state plus the previous pass's snapshot, never from the raw event
    function reconcile(windows) {
        const list = windows || [];
        const seen = {};

        // Urgent, already-known windows that are not focused: the only
        // windows allowed to take or keep the alert
        const alertable = [];

        for (let i = 0; i < list.length; i++) {
            const window = list[i];
            const address = String(window.address || "");
            if (!address)
                continue;

            seen[address] = true;

            const firstSight = root.known.indexOf(address) === -1;
            const urgent = window.urgent === true;
            const focused = window.focused === true || address === root.focusedAddress;

            if (firstSight) {
                // A window that opens with the urgent hint still set is
                // baseline state, not an event
                root.known.push(address);
                root.urgentState[address] = urgent;
                continue;
            }

            if (urgent && !focused)
                alertable.push(address);

            if (urgent && !root.urgentState[address] && !focused)
                root.hold(address, list);

            root.urgentState[address] = urgent;
        }

        // Forget windows that closed, so a later window reusing the address
        // is treated as new again
        for (const address in root.urgentState) {
            if (seen[address])
                continue;
            delete root.urgentState[address];
            const at = root.known.indexOf(address);
            if (at !== -1)
                root.known.splice(at, 1);
        }

        let urgentWindows = [];
        for (const address in root.urgentState)
            if (root.urgentState[address])
                urgentWindows.push(address);

        if (urgentWindows.length === 0) {
            root.release();
        } else if (urgentWindows.indexOf(root.criticalAddress) === -1) {
            // The window we were showing cleared its flag (or was never
            // eligible); follow another already-known urgent window.
            // Newly seen and focused windows are not in alertable, so they
            // can never take the card
            if (alertable.length > 0)
                root.hold(alertable[0], list);
            else if (root.criticalAddress !== "")
                root.release();
        }
    }

    function seed() {
        const list = root.currentWindows();
        for (let i = 0; i < list.length; i++) {
            const address = String(list[i].address || "");
            if (!address || root.known.indexOf(address) !== -1)
                continue;
            root.known.push(address);
            root.urgentState[address] = list[i].urgent === true;
        }
    }

    // A raw event is only a hint to re-read state; the state itself decides
    // whether anything is announced
    Connections {
        target: Hyprland

        function onRawEvent(event) {
            if (event.name === "activewindow")
                root.focusedAddress = String(event.data || "").split(",")[0];

            if (event.name === "urgent" || event.name === "openwindow"
                || event.name === "closewindow" || event.name === "activewindow"
                || event.name === "workspace" || event.name === "activespecial"
                || event.name === "activespecialv2") {
                settle.restart();
            }
        }
    }

    // Let the toplevel table catch up with the event before reading it
    Timer {
        id: settle

        interval: 150
        onTriggered: root.reconcile(root.currentWindows())
    }

    // Also catch a flag changing without an accompanying raw event
    Timer {
        interval: 2000
        running: true
        repeat: true
        onTriggered: root.reconcile(root.currentWindows())
    }

    // The critical-window alert's card content: a one-liner that fills the shared alert width
    Component {
        id: criticalCard

        RowLayout {
            spacing: 8

            Icon {
                name: "bell"
                size: 16
                color: Config.amberColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Attention Needed"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: "Window · " + root.criticalTitle
                color: Config.foregroundColor
                opacity: 0.45
                font.pixelSize: 13
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignRight
                verticalAlignment: Text.AlignVCenter
                Layout.fillWidth: true
            }
        }
    }

    Component.onCompleted: {
        AlertService.register("critical-window", criticalCard, AlertService.critical);
        root.seed();
    }

    // Namespaced under alert- so per-alert targets never collide with
    // other modules or other alerts' subjects
    IpcHandler {
        target: "alert-critical-window"

        // quickshell ipc call alert-critical-window display "Discord"
        function display(name: string): void {
            root.criticalTitle = name || "Window";
            AlertService.push("critical-window");
        }
    }

    // Window-state simulation for walking the trigger without making an
    // app actually demand attention. Each entry is address:title:urgent:
    // focused, separated by '|':
    //
    //   quickshell ipc call critical-sim windows "0x1:Mail:true:false"
    //   quickshell ipc call critical-sim clear
    IpcHandler {
        target: "critical-sim"

        function windows(spec: string): void {
            const list = String(spec || "").split("|").filter(Boolean).map(entry => {
                const parts = entry.split(":");
                return {
                    address: parts[0] || "",
                    title: parts[1] || "Window",
                    urgent: parts[2] === "true",
                    focused: parts[3] === "true",
                };
            });
            root.simulatedWindows = list;
            root.reconcile(list);
        }

        function clear(): void {
            root.simulatedWindows = null;
            root.known = [];
            root.urgentState = ({});
            root.focusedAddress = "";
            root.release();
            root.seed();
        }
    }
}
