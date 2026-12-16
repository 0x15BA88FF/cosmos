pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import QtQuick

import "../config"

// Shared state for the island's simple toggles. They used to be local
// placeholders in ActionsView; keeping them here lets a keybind or a script
// change the same state as the button, and lets the alerts fire off the state
// rather than off a click in a particular view.
//
// Two of them are no longer placeholders. Night light and always-awake each
// need a program *held* running for the state to mean anything, which is why
// each has a Process rather than a one-shot command — the state and the thing
// providing it cannot drift apart if the flag is the only thing that starts and
// stops it.
//
// The dark-theme toggle has left for ThemeService, which owns the theme choice
// as a choice of several rather than a boolean.
Singleton {
    id: root

    property bool nightLight: false
    property bool alwaysAwake: false
    property bool lidAwake: false

    // ---- night light -----------------------------------------------------
    //
    // **The daemon runs for the whole session and the temperature is what the
    // toggle changes.** That is the opposite of how this started, and the
    // difference is what makes the control a real one.
    //
    // It used to be the process's *lifetime*: `hyprsunset -t 4000` started on
    // and killed off. Which works, barely, and makes two things impossible —
    // changing the warmth while it is on (the number was a `readonly` constant
    // because nothing could have applied a new one), and knowing what the
    // screen is actually wearing (the only state was "is the process up").
    //
    // Measured on hyprsunset 0.4.0: it opens an IPC socket and `hyprctl
    // hyprsunset …` drives it — `temperature <K>` sets the ramp, `temperature`
    // reads it back, and `identity` returns the screen to no shift at all. So
    // the daemon is held up unconditionally at identity, and both the toggle and
    // the slider are one request against it. Verified by hand before writing
    // any of this: `temperature 4000` then `temperature` answers 4000.
    //
    // Nothing else on this system starts hyprsunset (it is only in
    // modules/hyprland.nix's package list), so the shell owning the daemon is
    // not a second claim on the ramp.

    // The warmth asked for while the night light is on, in kelvin. Mutable, and
    // the slider's value: 6500 is daylight and the bottom of the range is
    // candlelight, so this is the one setting here a person actually tunes.
    property int nightLightTemperature: Config.nightLightDefaultTemperature

    // Whether the daemon is up and therefore whether a request can be *sent*
    // right now. A request against a socket that is not there fails silently,
    // so this is "is there something to talk to", not "did we try".
    readonly property bool nightLightReady:
        ToolsService.has("hyprsunset") && sunset.running

    // Whether night light is a thing this machine can do at all, which is a
    // different question and the one the controls should be gated on.
    //
    // The two were conflated, and the control paid for it: the view disabled
    // itself on `nightLightReady`, so every moment the daemon was between
    // lives — it had exited and Quickshell had not restarted it yet — the
    // toggle went dead and took the warmth slider behind it with it, because
    // the right click that opens that slider is on the same button.
    //
    // Gating on "installed" instead means the control is always live and the
    // flags below are *intent*: set them whenever, and `onNightLightReadyChanged`
    // applies them the moment there is a daemon to apply them to. That is what
    // makes "turn it on now so it is on later" work, and it is the behaviour
    // every other toggle in this panel already has — none of the others ask
    // whether their backend happens to be answering before letting you press
    // them.
    readonly property bool nightLightAvailable: ToolsService.has("hyprsunset")

    // Held for the session rather than for the toggle. `--identity` is the
    // no-shift start: the daemon is up, holding the ramp, and changing nothing
    // until it is asked to.
    Process {
        id: sunset

        running: ToolsService.has("hyprsunset")
        command: ["hyprsunset", "--identity"]

        // A daemon that exits on its own — a second instance already holding
        // the ramp, or the compositor refusing it — used to switch
        // `nightLight` off here, on the reasoning that the control should stop
        // claiming a warmth nothing is applying.
        //
        // It no longer does, because that reasoning confuses the setting with
        // its effect. `nightLight` is what the user asked for; whether a daemon
        // is currently alive to honour it is `nightLightReady`, and the tooltip
        // reports both separately. Clearing the request on exit meant a daemon
        // that died and restarted silently turned night light off and left the
        // screen cold, with nothing in the panel saying why — and it made
        // "switch it on now, for later" impossible, since the next blip erased
        // the answer.
        //
        // `running` is bound, so Quickshell restarts it, and
        // `onNightLightReadyChanged` re-applies the request when it comes back.
        onExited: function(exitCode, exitStatus) {}
    }

    // One request, against the daemon above. Detached rather than tracked: it
    // is a socket write that answers "ok", and a Process per temperature step
    // would be a tracked object per drag frame.
    function applyNightLight(): void {
        if (!root.nightLightReady)
            return;

        Quickshell.execDetached(["hyprctl", "hyprsunset",
            root.nightLight ? "temperature" : "identity"]
            .concat(root.nightLight ? [String(root.nightLightTemperature)] : []));
    }

    onNightLightChanged: root.applyNightLight()
    onNightLightTemperatureChanged: root.applyNightLight()

    // The daemon comes up a moment after the shell does, so the flag may
    // already be true (restored by nothing today, but a keybind can set it
    // before the socket exists). Applying on readiness is what makes the state
    // and the screen agree whichever order they arrive in.
    onNightLightReadyChanged: if (root.nightLightReady) root.applyNightLight()

    function setNightLightTemperature(kelvin: int): void {
        root.nightLightTemperature = Math.max(
            Config.nightLightMinTemperature,
            Math.min(Config.nightLightMaxTemperature, Math.round(kelvin)));
    }

    // 0..1 over the configured range, which is what a slider speaks. Inverted
    // deliberately: *more* night light is a *lower* temperature, so a slider
    // that filled as the number rose would fill as the effect weakened.
    readonly property real nightLightLevel:
        1 - (root.nightLightTemperature - Config.nightLightMinTemperature)
            / Math.max(1, Config.nightLightMaxTemperature
                          - Config.nightLightMinTemperature)

    function setNightLightLevel(level: real): void {
        const span = Config.nightLightMaxTemperature
            - Config.nightLightMinTemperature;

        root.setNightLightTemperature(Config.nightLightMaxTemperature
            - Math.max(0, Math.min(1, level)) * span);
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

    // ---- awake with the lid shut -----------------------------------------
    //
    // Closing the lid suspends this machine, and a suspend takes the network
    // with it — which is the whole problem: work left running over SSH, or an
    // agent mid-task, does not survive the lid coming down. Measured, so that
    // the next person does not have to guess which layer does it: nothing in
    // modules/ sets a lid policy, so logind's default stands
    // (`HandleLidSwitch` reads `suspend` over DBus) and the journal says
    // "Lid closed." / "Suspending..." in the same second. The compositor and
    // hypridle have nothing to do with it.
    //
    // A second inhibitor rather than more `--what=` on the one above, and the
    // split is the point. `handle-lid-switch` is the only thing that stops
    // logind acting on the lid; `idle:sleep`, which always-awake holds, also
    // stops the screen dimming and locking while the lid is *open*. Folding
    // them together would mean you could not keep the lid alive without
    // giving up the idle lock, so each lock names one thing and the two
    // compose.
    //
    // What this deliberately does *not* inhibit: hypridle still reaches its
    // own timeout with the lid shut and still locks. That is wanted — the
    // machine is awake and reachable, and the screen should not be open.
    Process {
        id: lidInhibit

        running: root.lidAwake && ToolsService.has("systemd-inhibit")

        command: [
            "systemd-inhibit",
            "--what=handle-lid-switch",
            "--who=cosmos island",
            "--why=Awake with the lid shut",
            "--mode=block",
            "sleep",
            "infinity"
        ]

        // The flag follows the lock, not the other way round: if the holder
        // dies the lid suspends again, and a tile still reading On would be
        // the one lie this mode cannot afford to tell.
        onExited: function(exitCode, exitStatus) {
            root.lidAwake = false;
        }
    }

    // Lock on the way down.
    //
    // With the mode off this is already handled and not by us: the lid
    // suspends, and hypridle's `before_sleep_cmd` locks before it does
    // (modules/hyprland.nix). The mode removes the suspend, so it has to put
    // the lock back — otherwise a laptop that is shut, running and on the
    // network opens straight into a live session.
    //
    // Keyed to `LidService.closed`, which honours the `lid-sim` IPC: closing
    // the lid in simulation locks for real, which is deliberate — it is the
    // only way to exercise this without a hinge.
    Connections {
        target: LidService

        function onClosedChanged() {
            if (root.lidAwake && LidService.closed)
                CommandService.run(Config.lockCommand);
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
    function toggleLidAwake() { root.lidAwake = !root.lidAwake; }

    IpcHandler {
        target: "toggles"

        // quickshell ipc call toggles setPowerProfile performance
        function setPowerProfile(mode: string): void { root.setPowerProfile(mode); }
        function getPowerProfile(): string { return root.powerProfile; }

        // quickshell ipc call toggles setNightLight true
        function setNightLight(on: bool): void { root.nightLight = on; }
        function toggleNightLight(): void { root.toggleNightLight(); }

        // quickshell ipc call toggles temperature 3500
        function temperature(kelvin: int): void {
            root.setNightLightTemperature(kelvin);
        }

        function nightLightState(): string {
            return JSON.stringify({
                on: root.nightLight,
                ready: root.nightLightReady,
                temperature: root.nightLightTemperature,
                level: Math.round(root.nightLightLevel * 100) / 100
            });
        }

        function setAlwaysAwake(on: bool): void { root.alwaysAwake = on; }
        function toggleAlwaysAwake(): void { root.toggleAlwaysAwake(); }

        // quickshell ipc call toggles setLidAwake true
        function setLidAwake(on: bool): void { root.lidAwake = on; }
        function toggleLidAwake(): void { root.toggleLidAwake(); }
        function lidAwakeState(): bool { return root.lidAwake; }
    }
}
