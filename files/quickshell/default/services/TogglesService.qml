pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Shared state for the island's simple toggles. They used to be local
// placeholders in ActionsView; keeping them here lets a keybind or a script
// change the same state as the button, and lets the alerts fire off the
// state rather than off a click in a particular view
Singleton {
    id: root

    property bool nightLight: false
    property bool alwaysAwake: false
    property bool darkTheme: false

    IpcHandler {
        target: "toggles"

        // quickshell ipc call toggles setNightLight true
        function setNightLight(on: bool): void { root.nightLight = on; }
        function toggleNightLight(): void { root.nightLight = !root.nightLight; }

        function setAlwaysAwake(on: bool): void { root.alwaysAwake = on; }
        function toggleAlwaysAwake(): void { root.alwaysAwake = !root.alwaysAwake; }

        function setDarkTheme(on: bool): void { root.darkTheme = on; }
        function toggleDarkTheme(): void { root.darkTheme = !root.darkTheme; }
    }
}
