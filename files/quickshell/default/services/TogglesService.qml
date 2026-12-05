pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import QtQuick

// Shared state for the island's simple toggles. They used to be local
// placeholders in ActionsView; keeping them here lets a keybind or a script
// change the same state as the button, and lets the alerts fire off the state
// rather than off a click in a particular view.
//
// Two of them are no longer placeholders. Night light and always-awake are each
// a program that has to be *held* running for the state to mean anything, which
// is why they are Processes bound to the flag rather than one-shot commands: the
// state and the thing providing it cannot drift apart if the flag is the only
// thing that starts and stops it.
//
// The dark-theme toggle has left for ThemeService, which owns the theme choice
// as a choice of several rather than a boolean.
Singleton {
    id: root

    property bool nightLight: false
    property bool alwaysAwake: false

    // ---- night light -----------------------------------------------------

    // Colour temperature hyprsunset is asked for, in kelvin. Warm enough to
    // read as evening light without going orange.
    readonly property int nightLightTemperature: 4000

    // hyprsunset holds the gamma ramp for as long as it runs, so the toggle is
    // the process's lifetime. Gated on the binary being installed: without the
    // gate the flag would latch on against a process that exits immediately,
    // and the island would show a lit button over nothing.
    Process {
        id: sunset

        running: root.nightLight && ToolsService.has("hyprsunset")
        command: ["hyprsunset", "-t", String(root.nightLightTemperature)]

        // Covers hyprsunset exiting on its own — a second instance already
        // holding the ramp, or the compositor refusing it. The flag follows the
        // process so the button stops claiming a warmth nothing is applying.
        onExited: function(exitCode, exitStatus) {
            root.nightLight = false;
        }
    }

    // ---- always awake ----------------------------------------------------

    // A logind inhibitor lock, held open by a process that does nothing else.
    // `idle` is what stops hypridle dimming and locking, `sleep` is what stops
    // the suspend that would follow; hypridle honours logind's inhibitors, so
    // one lock covers both the compositor's idle handling and systemd's.
    Process {
        id: inhibit

        running: root.alwaysAwake && ToolsService.has("systemd-inhibit")

        command: [
            "systemd-inhibit",
            "--what=idle:sleep",
            "--who=cosmos island",
            "--why=Always awake",
            "--mode=block",
            "sleep",
            "infinity"
        ]

        onExited: function(exitCode, exitStatus) {
            root.alwaysAwake = false;
        }
    }

    // ---- power profile ---------------------------------------------------

    // The profile is power-profiles-daemon's, not ours. It used to be a plain
    // string here that nothing acted on, so the island's performance submenu
    // highlighted a mode the machine was not in — and a profile changed from
    // powerprofilesctl or by a firmware event never showed up at all.
    //
    // Quickshell binds the daemon directly (the same `PowerProfiles` the
    // power-profile alert reads), so this is a *view* onto it: the string form
    // the island's buttons are written against, with the daemon as the one
    // source of truth underneath.
    readonly property string powerProfile: {
        if (PowerProfiles.profile === PowerProfile.PowerSaver)
            return "savings";
        if (PowerProfiles.profile === PowerProfile.Performance)
            return "performance";
        return "balanced";
    }

    readonly property string powerProfileName: root.powerProfile === "savings"
        ? "Power saver"
        : root.powerProfile === "performance" ? "Performance" : "Balanced"

    // Whether the machine offers a performance profile at all. Laptops on
    // battery-only firmware often do not, and a button for a mode the daemon
    // will refuse is worth dimming rather than hiding — the mode exists, this
    // machine just cannot take it.
    readonly property bool hasPerformanceProfile: PowerProfiles.hasPerformanceProfile

    function setPowerProfile(mode) {
        if (mode === "savings")
            PowerProfiles.profile = PowerProfile.PowerSaver;
        else if (mode === "performance")
            PowerProfiles.profile = PowerProfile.Performance;
        else
            PowerProfiles.profile = PowerProfile.Balanced;
    }

    // The toggles themselves live on the singleton, not inside the IpcHandler
    // below.
    //
    // They used to be declared only inside it, which makes them methods of the
    // *handler* and not of this object — so calling one from QML was a
    // TypeError, and the island's always-awake and dark-theme buttons silently
    // did nothing but log (DI-034). One implementation here, with the IPC
    // delegating to it, is reachable from both.
    function toggleNightLight() { root.nightLight = !root.nightLight; }
    function toggleAlwaysAwake() { root.alwaysAwake = !root.alwaysAwake; }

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
    }
}
