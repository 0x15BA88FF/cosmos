pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Turning this machine's touchpad and touchscreen off and on, through Hyprland.
//
// The equivalent of `swaymsg input <id> events disabled`, which is how this was
// done before this machine ran Hyprland: the compositor is the thing holding
// libinput's handle on the device, so the compositor is what can stop it
// delivering events. Nothing here touches sysfs, unbinds a driver or needs a
// privilege.
//
// **The two halves go in through different doors, and that is the one thing to
// understand here.**
//
//   - The **touchscreen** has a global config option — `input:touchdevice:enabled`
//     — so it is set with `hl.config{ input = { touchdevice = { enabled = … } } }`
//     and, crucially, *read back*: `hyprctl getoption input:touchdevice:enabled`
//     answers, so this service can tell whether the write landed rather than
//     assuming it. It also covers a touch device plugged in later, because the
//     option is not addressed to a device name.
//   - The **touchpad** has no global equivalent (there is `input:touchpad:*` for
//     natural scroll, tap behaviour and the rest, but no `enabled` — checked
//     against this build's own option list), so it has to be the per-device
//     form: `hl.device{ name = "<name>", enabled = … }`. Device configs are
//     *not* readable with `getoption` under the Lua config manager, so there is
//     no confirmation for this half. See `touchpadVerified` for what is known
//     instead.
//
// **How we know an eval actually applies**, since a call that cannot be read
// back is otherwise an act of faith: `hl.device{ name = "power-button",
// kb_layout = "de" }` through `hyprctl eval` changed that keyboard's
// `active_keymap` in `hyprctl devices -j` from "English (US)" to "German"
// immediately, and back. So a runtime eval does re-run Hyprland's
// apply-device-configs pass rather than only storing a value for the next
// reload — which is the mechanism `enabled` rides on. (Restored afterwards.)
//
// Three other routes were tried first and are recorded so they are not tried
// again:
//
//   - `hyprctl keyword device[<name>]:enabled false` is the documented way and
//     **does not work here**: this Hyprland is configured in Lua and answers
//     "keyword can't work with non-legacy parsers. Use eval."
//   - `hl.config{ device = { … } }` is rejected — "unknown config key
//     'device.<name>.enabled'", and `device.name`/`device.enabled` likewise.
//   - `hl.device{ … }` through `Hyprland.dispatch` is rejected too: Quickshell's
//     dispatch wraps what it is given in `hl.dispatch(<string>)`, which wants a
//     *dispatcher*, and answers "expected a dispatcher (e.g.
//     hl.dsp.window.close())". So both calls go through `hyprctl eval`.
//
// The touchpad's name is discovered rather than written down, because it is this
// laptop's: `elan0712:00-04f3:30fd-touchpad` here and something else anywhere
// else. `hyprctl devices -j` lists them, the touchpad is a *mouse* whose name
// ends in "touchpad" and the touchscreen is whatever is in the `touch` array.
//
// **Nothing here is persisted, and that is deliberate.** Disabling the pointer
// you would use to re-enable it is a real trap, so the escape hatches are
// stacked: the keybind (Super+Shift+T) is always there, the island's keyboard
// navigation can reach the tile, and a shell restart leaves the devices at
// whatever the compositor's own config says — which is enabled. A flag that
// survived a restart would turn a misclick into a login problem.
Singleton {
    id: root

    // Whether each is *meant* to be on. Both default true, which is what the
    // compositor's config leaves them at, so the flags start out telling the
    // truth rather than claiming a state nothing has applied.
    property bool touchpad: true
    property bool screenInput: true

    // The device names this machine actually has. Empty until the probe lands,
    // which is what `probed` is for: "there is no touchpad" and "we have not
    // looked yet" must not look the same to a control.
    property var touchpadDevices: []
    property var touchDevices: []

    property bool probed: false

    readonly property bool hasTouchpad: root.touchpadDevices.length > 0
    readonly property bool hasTouchscreen: root.touchDevices.length > 0

    // ---- applying it -------------------------------------------------------
    //
    // One `hyprctl eval` per call, each answering "ok" or an error this reads
    // back. A Process rather than `execDetached` for the reason the backlight's
    // write is one: a spawn that succeeded is not a change that landed, and a
    // control that silently refuses to move is the worst state it can be in.
    property string lastError: ""

    function evaluate(call: string): void {
        // One at a time is enough: this fires on a deliberate toggle, not per
        // frame. A fresh Process per call rather than one reused, so two calls
        // cannot overwrite each other's command mid-spawn.
        const runner = evaluator.createObject(root, { call: call });
        if (runner !== null)
            runner.running = true;
    }

    Component {
        id: evaluator

        Process {
            required property string call

            command: ["hyprctl", "eval", call]

            stdout: StdioCollector {
                onStreamFinished: {
                    const answer = String(this.text).trim();

                    root.lastError = answer.startsWith("ok") || answer === ""
                        ? "" : answer.split("\n")[0];

                    if (root.lastError !== "")
                        console.warn("InputDevicesService: " + root.lastError);
                    else
                        root.confirm();
                }
            }
        }
    }

    // ---- the touchpad ------------------------------------------------------
    //
    // Per device, because there is no global `enabled` for a pointer. Every
    // touchpad this machine has, which on a laptop is one — a second would be
    // an external one, and "turn the touchpad off" means both.
    function applyTouchpad(): void {
        for (const name of root.touchpadDevices) {
            root.evaluate("return hl.device{ name = \"" + name
                + "\", enabled = " + (root.touchpad ? "true" : "false") + " }");
        }
    }

    // Whether the touchpad's state can be confirmed at all. It cannot:
    // `hyprctl getoption device:<name>:enabled` answers "no such option" under
    // the Lua config manager even for a device config that has just been
    // accepted and applied (measured). Published rather than left implicit
    // because a control that cannot be verified should say so somewhere, and
    // this is the somewhere.
    readonly property bool touchpadVerified: false

    // ---- the touchscreen ---------------------------------------------------
    //
    // Global, and therefore readable. `input:touchdevice:enabled` is a real
    // config option in this build, it is accepted at runtime through eval, and
    // `getoption` reports the new value immediately afterwards — all three
    // measured.
    function applyScreenInput(): void {
        root.evaluate("return hl.config{ input = { touchdevice = { enabled = "
            + (root.screenInput ? "true" : "false") + " } } }");
    }

    // What the compositor says the option is, as opposed to what this service
    // asked for. `null` until it has been read once.
    property var screenInputApplied: null

    readonly property bool screenInputAgrees:
        root.screenInputApplied === null
        || root.screenInputApplied === root.screenInput

    function confirm(): void {
        if (!confirmer.running)
            confirmer.running = true;
    }

    Process {
        id: confirmer

        command: ["hyprctl", "getoption", "input:touchdevice:enabled", "-j"]

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(String(this.text));

                    // `getoption -j` reports a bool as `{"int": 0|1, ...}` or
                    // `{"bool": true}` depending on the option's declared type,
                    // so both are read rather than guessing which.
                    const value = data.bool !== undefined
                        ? data.bool === true : Number(data.int) !== 0;

                    root.screenInputApplied = value;

                    if (value !== root.screenInput) {
                        console.warn("InputDevicesService: asked for touch "
                            + "input " + (root.screenInput ? "on" : "off")
                            + ", Hyprland reports "
                            + (value ? "on" : "off"));
                    }
                } catch (error) {
                    console.warn("InputDevicesService: could not read "
                        + "input:touchdevice:enabled (" + error + ")");
                }
            }
        }
    }

    onTouchpadChanged: root.applyTouchpad()
    onScreenInputChanged: root.applyScreenInput()

    function setTouchpad(on: bool): void { root.touchpad = on === true; }
    function setScreenInput(on: bool): void { root.screenInput = on === true; }

    function toggleTouchpad(): void { root.touchpad = !root.touchpad; }
    function toggleScreenInput(): void { root.screenInput = !root.screenInput; }

    // ---- finding the devices ----------------------------------------------
    //
    // Once at startup. The set only changes when hardware is plugged in, and
    // `refresh()` is there for that — an external mouse arriving does not change
    // which device is *this* machine's touchpad.
    function refresh(): void {
        if (!probe.running)
            probe.running = true;
    }

    Component.onCompleted: root.refresh()

    Process {
        id: probe

        command: ["hyprctl", "devices", "-j"]

        stdout: StdioCollector {
            onStreamFinished: {
                const pads = [];
                const touches = [];

                try {
                    const data = JSON.parse(String(this.text));

                    // A touchpad is a *mouse* to libinput, told apart by its
                    // name — there is no type field that says so. Matching the
                    // suffix rather than a substring: "elan0712:…-touchpad" is
                    // the pad and "elan0712:…-mouse" is the same chip's pointer,
                    // and a device merely *called* touchpad-something is not one.
                    for (const mouse of data.mice ?? []) {
                        const name = String(mouse.name ?? "");
                        if (name.endsWith("touchpad") || name.endsWith("touchpad-2"))
                            pads.push(name);
                    }

                    for (const touch of data.touch ?? [])
                        touches.push(String(touch.name ?? ""));
                } catch (error) {
                    console.warn("InputDevicesService: could not read "
                        + "`hyprctl devices -j` (" + error + ")");
                }

                root.touchpadDevices = pads;
                root.touchDevices = touches;
                root.probed = true;

                // Read the touch option once at startup, so the flag starts out
                // agreeing with the compositor rather than merely claiming to.
                root.confirm();

                // Whatever the flags say, make the touchpad agree. Only the
                // touchpad: it is addressed *by device name*, so a flag set
                // before this probe landed had nothing to apply itself to —
                // which a keybind fired at login can do. The touch option is
                // global, so it was already applied the moment it changed.
                root.applyTouchpad();
            }
        }
    }

    IpcHandler {
        target: "input-devices"

        // quickshell ipc call input-devices setTouchpad false
        function setTouchpad(on: bool): void { root.setTouchpad(on); }
        function setScreenInput(on: bool): void { root.setScreenInput(on); }

        function toggleTouchpad(): void { root.toggleTouchpad(); }
        function toggleScreenInput(): void { root.toggleScreenInput(); }

        function refresh(): void { root.refresh(); }

        // Re-read the touch option from the compositor, which is the one half of
        // this that can be checked:
        //
        //   quickshell ipc call input-devices confirm
        function confirm(): void { root.confirm(); }

        function state(): string {
            return JSON.stringify({
                probed: root.probed,
                touchpad: root.touchpad,
                screenInput: root.screenInput,
                touchpadDevices: root.touchpadDevices,
                touchDevices: root.touchDevices,

                // What the compositor says, against what was asked for. The
                // touchpad's half is deliberately absent rather than guessed:
                // see `touchpadVerified`.
                applied: {
                    screenInput: root.screenInputApplied,
                    agrees: root.screenInputAgrees,
                    touchpad: null
                },

                lastError: root.lastError
            });
        }
    }
}
