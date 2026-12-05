pragma Singleton

import Quickshell
import Quickshell.Bluetooth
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
