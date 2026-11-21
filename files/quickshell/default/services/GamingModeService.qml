pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Whether gaming mode is on. The island's gaming-mode button and the IPC
// command below both write this one state; alerts watch the state itself,
// so a mode change from a Steam launch script or a keybind pops the same
// card as a click in the island
Singleton {
    id: root

    property bool active: false

    IpcHandler {
        target: "gaming-mode"

        // quickshell ipc call gaming-mode toggle
        function toggle(): void { root.active = !root.active; }
        function set(on: bool): void { root.active = on; }
        function isActive(): bool { return root.active; }
    }
}
