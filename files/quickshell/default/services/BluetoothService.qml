// The `Connections` objects below live inside `Instantiator` delegates, i.e. in
// nested components, and they read `root` — this singleton. Bound makes that
// capture explicit and checkable rather than resolved through the creation
// context at runtime (DI-021), and every model property is declared `required`.
pragma ComponentBehavior: Bound
pragma Singleton

import Quickshell
import Quickshell.Bluetooth
import QtQml.Models
import Quickshell.Io
import QtQuick

Singleton {
    id: root

    readonly property bool enabled: Bluetooth.defaultAdapter
        ? Bluetooth.defaultAdapter.enabled
        : false

    // Whether BlueZ gave us an adapter at all. Null means the machine has no
    // Bluetooth hardware, or bluetoothd is not running — either way there is
    // nothing to switch, so a control reads this and hides itself rather than
    // offering a toggle that silently does nothing.
    readonly property bool adapterPresent: Bluetooth.defaultAdapter !== null

    // Switching the adapter takes two things, and the second one is only
    // obvious once you have watched the first fail.
    //
    // `BluetoothAdapter.enabled` is a writable property on Quickshell's BlueZ
    // binding, so powering the adapter is a property write rather than a
    // `bluetoothctl power on` subprocess. That is the native half, and it is
    // what drives this service's own `enabled` and so the UI.
    //
    // But BlueZ cannot power an adapter that rfkill is holding down.
    // Measured on this machine: `rfkill list` reported the adapter
    // "Soft blocked: yes" and BlueZ reported `PowerState: off-blocked`, and
    // the property write was accepted and did nothing — `enabled` stayed
    // false. With the block cleared the very same write powered the adapter
    // on immediately. That block is not an exotic state either: it is how
    // "turn Bluetooth off" is usually implemented, so an adapter switched off
    // by anything else on the system is likely to be found exactly this way.
    //
    // So rfkill runs alongside the property write rather than instead of it:
    // the property is what the UI reads, and rfkill is what makes the radio
    // actually able to come up. Unlike Wi-Fi, where NetworkManager owns rfkill
    // itself and `Networking.wifiEnabled` therefore needs no help, nothing is
    // managing the Bluetooth block on our behalf.
    //
    // Guarded on the adapter existing, which is what keeps a machine with no
    // Bluetooth from throwing on a null dereference.
    // Set while an unblock is in flight, so the power-on can wait for it
    property bool pendingPowerOn: false

    function setEnabled(on: bool): void {
        if (!Bluetooth.defaultAdapter)
            return;

        if (on !== true) {
            // Power down while BlueZ is still permitted to, *then* block. The
            // other order leaves BlueZ looking at an adapter it cannot touch
            // and the power-off request has nowhere to land.
            Bluetooth.defaultAdapter.enabled = false;
            root.rfkill("block");
            return;
        }

        // Coming up, the block has to be gone before the write — and rfkill is
        // a subprocess, so "before" means *after it exits*, not on the next
        // line. Writing immediately is the bug this flag exists to avoid: the
        // property write would land on a still-blocked adapter, be accepted,
        // and do nothing.
        root.pendingPowerOn = true;
        root.rfkill("unblock");
    }

    function toggleEnabled(): void {
        root.setEnabled(!root.enabled);
    }

    // rfkill needs no privileges for this on NixOS — verified by running both
    // directions as the shell's own user — so it is a plain Process and not a
    // polkit dance.
    function rfkill(action: string): void {
        blocker.command = ["rfkill", action, "bluetooth"];
        blocker.running = true;
    }

    Process {
        id: blocker

        // The power-on half of setEnabled, resumed once the radio is allowed
        // to come up. It runs whatever the exit code was: an adapter that was
        // never blocked makes `rfkill unblock` a successful no-op, and one
        // where rfkill failed outright is still worth attempting the native
        // write on, because that is the path that works when nothing is
        // holding the radio down.
        onExited: {
            if (!root.pendingPowerOn)
                return;

            root.pendingPowerOn = false;

            if (Bluetooth.defaultAdapter)
                Bluetooth.defaultAdapter.enabled = true;
        }
    }

    // Demo overrides for the Bluetooth alerts: null means "read BlueZ".
    // Driven over IPC below so pairing and low-battery transitions can be
    // walked through without a physical peripheral
    property var simulatedDevices: null

    readonly property var connectedDevices: simulatedDevices !== null
        ? simulatedDevices
        : root.realConnectedDevices

    readonly property var realConnectedDevices: Bluetooth.devices.values.filter(
        device => device.connected
    )

    readonly property bool discovering: Bluetooth.defaultAdapter
        ? Bluetooth.defaultAdapter.discovering
        : false

    readonly property bool transitioning: Bluetooth.devices.values.some(
        device => device.state === BluetoothDeviceState.Connecting
            || device.state === BluetoothDeviceState.Disconnecting
    )

    readonly property bool searching: discovering || transitioning

    // ---- the device list the tile's chevron opens ---------------------------
    //
    // What is paired, what is in range, and the one gesture that does the right
    // thing to either.
    //
    // **Read from BlueZ and not from `connectedDevices` above**, deliberately:
    // that one can be a *simulation* (the alert demos publish plain JS objects
    // with no `paired`, no `pair()` and no `dbusPath`), and a picker that could
    // be handed one would offer a row whose buttons call methods that are not
    // there. The simulation exists to drive the alerts; this is the real list.
    readonly property var allDevices: {
        const list = Bluetooth.devices.values.slice();

        // Connected first, then what we are paired with, then whatever the scan
        // has turned up — and alphabetically inside each band so a list that is
        // being added to while you read it does not reorder the part you are
        // looking at.
        //
        // `bonded` rather than `paired` for the middle band: BlueZ reports
        // `paired` for a device that has gone through pairing in this session
        // and `bonded` for one whose keys are *stored*, and it is the stored
        // ones that are still here after a restart. Both are true for the two
        // this machine knows, and keeping them separate matters for the one
        // case where they differ: a device that paired and was then forgotten
        // by the other end.
        function band(device) {
            if (device.connected)
                return 0;
            if (device.paired || device.bonded)
                return 1;

            return 2;
        }

        list.sort((a, b) => {
            const ab = band(a);
            const bb = band(b);
            if (ab !== bb)
                return ab - bb;

            return String(a.deviceName || a.name || a.address)
                .localeCompare(String(b.deviceName || b.name || b.address));
        });

        return list;
    }

    readonly property var pairedDevices: Bluetooth.devices.values.filter(
        device => device.paired || device.bonded
    );

    // ---- scanning ----------------------------------------------------------
    //
    // On while the picker is open and off the moment it closes, for the reason
    // the Wi-Fi scan is: discovery is expensive — it holds the radio in a duty
    // cycle that costs power and interferes with a connected headset's audio —
    // and nothing should pay for it while the surface that lists the results is
    // closed.
    //
    // The adapter's own property, so another client turning discovery on (a
    // settings app, `bluetoothctl scan on`) moves this shell's display too.
    function setDiscovering(on: bool): void {
        if (!Bluetooth.defaultAdapter || !root.enabled)
            return;

        Bluetooth.defaultAdapter.discovering = on === true;
    }

    // ---- the one gesture ---------------------------------------------------
    //
    // A row's body does the obvious thing to whatever state the device is in:
    // a connected device disconnects, a known one connects, an unknown one
    // pairs. Three cases rather than three controls, which is what keeps a
    // device list a list.
    //
    // **Pairing here is the "just works" kind and this shell does not pretend
    // otherwise.** A keyboard that wants a passkey typed in, or a device that
    // wants a yes/no comparison confirmed, needs a BlueZ *pairing agent* — a
    // DBus object BlueZ calls back into for the code — and Quickshell's binding
    // publishes `pair()` and no agent. So a headset, a speaker, a mouse or a
    // phone pairs from here, and a device that asks a question will time out
    // with "Pairing failed". `bluetoothctl` is the way through that, and the
    // status line says so rather than leaving a row spinning.
    function activate(device): void {
        if (!device)
            return;

        if (device.connected) {
            device.disconnect();
            return;
        }

        if (device.paired || device.bonded) {
            // Choosing to connect a device is also choosing to let it come
            // back: BlueZ will not let an *untrusted* device initiate a
            // connection, so a headset that was paired without the trust flag
            // works for one session and then appears dead the next day until
            // something on this machine asks it to connect again. Measured on
            // this machine's own WH-1000XM4, which was paired by something else
            // and reads "Paired, not trusted" in the picker.
            //
            // Done here rather than on sight: flipping a security flag on every
            // device BlueZ happens to remember would be this shell deciding
            // something it was not asked to. Connecting one is the user asking.
            if (!device.trusted)
                device.trusted = true;

            device.connect();
            return;
        }

        device.pair();
    }

    // Trusted on pair, which is what makes a headset come back on its own.
    //
    // BlueZ will not let an *untrusted* device initiate a connection, so a
    // headset paired without this reconnects only when something on this
    // machine asks it to — i.e. it pairs, works for one session, and then
    // appears dead when you turn it on the next day. Every pairing UI does
    // this; it is only surprising because it is invisible.
    Instantiator {
        model: root.allDevices

        delegate: Connections {
            required property var modelData

            target: this.modelData

            function onPairedChanged(): void {
                const device = this.target;
                if (device.paired && !device.trusted)
                    device.trusted = true;
            }
        }
    }

    function forgetDevice(device): void {
        if (!device)
            return;

        // Disconnect first: BlueZ removes a connected device happily enough,
        // but the audio stack on the other side of it does not — pipewire is
        // left holding a node for a link that is gone.
        if (device.connected)
            device.disconnect();

        device.forget();
    }

    // What a row says under the device's name. One line, and it elides, so each
    // case is the shortest true thing rather than a sentence.
    function deviceStatus(device): string {
        if (!device)
            return "";

        if (device.pairing)
            return "Pairing…";

        switch (device.state) {
        case BluetoothDeviceState.Connecting: return "Connecting…";
        case BluetoothDeviceState.Disconnecting: return "Disconnecting…";
        }

        if (device.connected) {
            return device.batteryAvailable
                ? "Connected · " + Math.round(device.battery * 100) + "%"
                : "Connected";
        }

        if (device.paired || device.bonded)
            return device.trusted ? "Paired" : "Paired, not trusted";

        if (device.blocked)
            return "Blocked";

        return "In range";
    }

    // The glyph for a device, mapped from the freedesktop icon name BlueZ
    // reports (`audio-headset`, `phone`, `input-keyboard`) onto this shell's
    // own set.
    //
    // A mapping and not a passthrough because the two sets have nothing to do
    // with each other: the icon set here is drawn for this island, and a name
    // it does not have resolves to `icons/<name>.svg`, which is a missing file
    // and a warning per row per frame. The fallback is the Bluetooth mark —
    // honest about the device being unidentified, where a wrong glyph claims
    // something.
    function deviceIcon(device): string {
        if (!device)
            return "bluetooth";

        const name = String(device.icon ?? "");

        if (name.startsWith("audio-card") || name.startsWith("audio-speaker"))
            return "volume-2";
        if (name.startsWith("audio-head") || name.startsWith("audio-"))
            return "headphones";
        if (name.startsWith("input-keyboard"))
            return "keyboard";
        if (name.startsWith("input-mouse") || name.startsWith("input-tablet"))
            return "touchpad";
        if (name.startsWith("input-gaming"))
            return "gamepad";
        if (name.startsWith("phone"))
            return "smartphone";
        if (name.startsWith("computer"))
            return "monitor";
        if (name.startsWith("printer") || name.startsWith("scanner"))
            return "image";
        if (name.startsWith("camera") || name.startsWith("video"))
            return "camera";
        if (name.startsWith("network"))
            return "router";

        return "bluetooth";
    }

    function deviceLabel(device): string {
        if (!device)
            return "";

        return String(device.deviceName || device.name || device.address || "Unknown");
    }

    // Bluetooth picker IPC. The list is otherwise only reachable through the
    // tile's chevron, and pairing from a script is the fastest way to exercise
    // the states this draws:
    //
    //   quickshell ipc call bluetooth scan true
    //   quickshell ipc call bluetooth devices
    //   quickshell ipc call bluetooth use "14:3F:A6:D5:A7:9C"
    //
    // Addressed by MAC and not by name: two of the same headset in a room have
    // one name between them.
    IpcHandler {
        target: "bluetooth"

        function scan(on: bool): void { root.setDiscovering(on); }

        function power(on: bool): void { root.setEnabled(on); }
        function toggle(): void { root.toggleEnabled(); }

        function devices(): string {
            return JSON.stringify(root.allDevices.map(d => ({
                address: d.address,
                name: root.deviceLabel(d),
                icon: root.deviceIcon(d),
                status: root.deviceStatus(d),
                connected: d.connected,
                paired: d.paired || d.bonded,
                trusted: d.trusted,
                battery: d.batteryAvailable ? Math.round(d.battery * 100) : null
            })));
        }

        function find(address: string): var {
            const want = String(address).toUpperCase();
            for (const device of root.allDevices) {
                if (String(device.address ?? "").toUpperCase() === want)
                    return device;
            }
            return null;
        }

        // The row's own gesture, so a script exercises the same path the
        // pointer does rather than a second one that could disagree about what
        // "use this device" means.
        function use(address: string): bool {
            const device = this.find(address);
            if (device === null)
                return false;

            root.activate(device);
            return true;
        }

        function forget(address: string): bool {
            const device = this.find(address);
            if (device === null)
                return false;

            root.forgetDevice(device);
            return true;
        }

        function state(): string {
            return JSON.stringify({
                adapter: Bluetooth.defaultAdapter
                    ? Bluetooth.defaultAdapter.name : null,
                enabled: root.enabled,
                discovering: root.discovering,
                known: root.pairedDevices.length,
                inRange: root.allDevices.length,
                connected: root.realConnectedDevices.length
            });
        }
    }

    // Bluetooth simulation IPC, for walking through the alerts without
    // touching a device. A negative battery means "no battery reported":
    //
    //   quickshell ipc call bluetooth-sim device "AA:BB" "Headphones" 0.15
    //   quickshell ipc call bluetooth-sim remove "AA:BB"
    //   quickshell ipc call bluetooth-sim stop
    IpcHandler {
        target: "bluetooth-sim"

        function device(address: string, name: string, battery: real): void {
            const list = root.connectedDevices.filter(d => d.address !== address);
            list.push({
                address: address,
                name: name,
                deviceName: name,
                icon: "",
                connected: true,
                batteryAvailable: battery >= 0,
                battery: Math.max(0, Math.min(1, battery)),
            });
            root.simulatedDevices = list;
        }

        function remove(address: string): void {
            root.simulatedDevices = root.connectedDevices.filter(d => d.address !== address);
        }

        function stop(): void { root.simulatedDevices = null; }
    }
}
