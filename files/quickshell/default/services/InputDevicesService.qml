pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Turning this machine's touchpad and touchscreen off and on.
//
// **These were two flags with nothing behind them** — a tile that said "No
// backend yet" for as long as the panel has existed. What they needed was the
// device *names*, which are per-machine, and the one call that changes a
// device's state at runtime, which took finding:
//
//   - `hyprctl keyword device[<name>]:enabled false` is the documented way and
//     **does not work here**: this Hyprland is configured in Lua and answers
//     "keyword can't work with non-legacy parsers. Use eval."
//   - `hl.config{ device = { … } }` is rejected too — "unknown config key
//     'device.<name>.enabled'", and `device.name`/`device.enabled` likewise.
//   - `hl.device{ name = "<name>", enabled = false }` is accepted (`ok`), and
//     that is what this uses — through `hyprctl eval`, **not** through
//     `Hyprland.dispatch`. Quickshell's dispatch wraps what it is given in
//     `hl.dispatch(<string>)`, which wants a *dispatcher*: handed a config call
//     it answers "hl.dispatch: expected a dispatcher (e.g.
//     hl.dsp.window.close())". Measured, after writing it the other way first.
//
// The names are discovered rather than written down, because they are this
// laptop's: `elan0712:00-04f3:30fd-touchpad` and `elan-touchscreen` here, and
// something else anywhere else. `hyprctl devices -j` lists them, the touchpad
// is a mouse whose name ends in "touchpad" and the touchscreen is whatever is
// in the `touch` array.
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
    // which is what `ready` is for: "there is no touchpad" and "we have not
    // looked yet" must not look the same to a control.
    property var touchpadDevices: []
    property var touchDevices: []

    property bool probed: false

    readonly property bool hasTouchpad: root.touchpadDevices.length > 0
    readonly property bool hasTouchscreen: root.touchDevices.length > 0

    // ---- applying it -------------------------------------------------------
    //
    // One `hyprctl eval` per device, each answering "ok" or an error this reads
    // back. A Process rather than `execDetached` for the reason the backlight's
    // write is one: a spawn that succeeded is not a change that landed, and a
    // control that silently refuses to move is the worst state it can be in.
    property string lastError: ""

    function apply(names: var, on: bool): void {
        for (const name of names)
            root.send(name, on);
    }

    function send(name: string, on: bool): void {
        const call = "return hl.device{ name = \"" + name + "\", enabled = "
            + (on ? "true" : "false") + " }";

        // One at a time is enough: there are two devices and this fires on a
        // deliberate toggle, not per frame. A fresh Process per call rather
        // than one reused, so two devices cannot overwrite each other's
        // command mid-spawn.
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
                }
            }
        }
    }

    function applyTouchpad(): void {
        root.apply(root.touchpadDevices, root.touchpad);
    }

    function applyScreenInput(): void {
        root.apply(root.touchDevices, root.screenInput);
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
    // `refresh()` is there for that — an external mouse arriving does not
    // change which device is *this* machine's touchpad.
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
                    // the pad and "elan0712:…-mouse" is the same chip's
                    // pointer, and a device merely *called* touchpad-something
                    // is not one.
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

                // Whatever the flags say, make the devices agree. They are
                // both true at startup and the compositor's config leaves them
                // enabled, so this normally writes what is already the case —
                // it matters when the probe lands *after* something has set a
                // flag, which a keybind fired at login can do.
                root.applyTouchpad();
                root.applyScreenInput();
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

        function state(): string {
            return JSON.stringify({
                probed: root.probed,
                touchpad: root.touchpad,
                screenInput: root.screenInput,
                touchpadDevices: root.touchpadDevices,
                touchDevices: root.touchDevices,
                lastError: root.lastError
            });
        }
    }
}
