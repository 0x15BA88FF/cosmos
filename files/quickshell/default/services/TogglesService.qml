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

    // Power profile: savings | balanced | performance. Moved out of
    // ActionsView for the same reason as the toggles above
    property string powerProfile: "balanced"

    readonly property string powerProfileName: root.powerProfile === "savings"
        ? "Power saver"
        : root.powerProfile === "performance" ? "Performance" : "Balanced"

    // The toggles themselves live on the singleton, not inside the IpcHandler
    // below.
    //
    // They used to be declared only inside it, which makes them methods of the
    // *handler* and not of this object — so `TogglesService.toggleDarkTheme()`
    // from QML was a TypeError and the island's always-awake and dark-theme
    // buttons silently did nothing but log (DI-034). One implementation here,
    // with the IPC delegating to it, is reachable from both.
    function toggleNightLight() { root.nightLight = !root.nightLight; }
    function toggleAlwaysAwake() { root.alwaysAwake = !root.alwaysAwake; }
    function toggleDarkTheme() { root.darkTheme = !root.darkTheme; }
    function setPowerProfile(mode) { root.powerProfile = mode; }

    IpcHandler {
        target: "toggles"

        // quickshell ipc call toggles setPowerProfile performance
        function setPowerProfile(mode: string): void { root.setPowerProfile(mode); }
        function getPowerProfile(): string { return root.powerProfile; }

        // quickshell ipc call toggles setNightLight true
        function setNightLight(on: bool): void { root.nightLight = on; }
        function toggleNightLight(): void { root.toggleNightLight(); }

        function setAlwaysAwake(on: bool): void { root.alwaysAwake = on; }
        function toggleAlwaysAwake(): void { root.toggleAlwaysAwake(); }

        function setDarkTheme(on: bool): void { root.darkTheme = on; }
        function toggleDarkTheme(): void { root.toggleDarkTheme(); }
    }
}
