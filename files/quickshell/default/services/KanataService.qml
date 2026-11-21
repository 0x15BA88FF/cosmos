pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Whether the kanata keyboard remapper is running. kanata is a system unit,
// but the polkit rule from the kanata module lets the desktop user start
// and stop it without a password. The unit can also be changed from a
// keybind or a terminal, so the state is polled instead of owned here
Singleton {
    id: root

    readonly property string unit: "kanata-internalKeyboard.service"

    property bool active: false

    // A start or stop is in flight; the poller stays quiet so a stale
    // reading cannot overwrite the optimistic state
    property bool pending: false

    function toggle() {
        if (!root.pending)
            root.setActive(!root.active);
    }

    function setActive(on) {
        if (root.pending)
            return;

        root.pending = true;
        root.active = on;

        controller.exec([
            "systemctl",
            on ? "start" : "stop",
            root.unit,
        ]);
    }

    Process {
        id: poll

        command: ["systemctl", "is-active", root.unit]

        stdout: StdioCollector {
            onStreamFinished: {
                if (root.pending)
                    return;

                // is-active prints activating/deactivating mid-transition;
                // only "active" means the keyboard is being remapped
                root.active = String(text || "").trim() === "active";
            }
        }
    }

    Process {
        id: controller

        onExited: function(exitCode, exitStatus) {
            root.pending = false;

            // Let a poll confirm what actually happened
            if (!poll.running)
                poll.running = true;
        }
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        triggeredOnStart: true

        onTriggered: if (!poll.running && !root.pending)
            poll.running = true
    }

    IpcHandler {
        target: "kanata"

        // quickshell ipc call kanata toggle
        function toggle(): void { root.toggle(); }
        function set(on: bool): void { root.setActive(on); }
        function isActive(): bool { return root.active; }
    }
}
