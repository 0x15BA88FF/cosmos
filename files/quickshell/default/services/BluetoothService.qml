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
