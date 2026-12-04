import QtQuick
import QtQuick.Layouts
import Quickshell.Io

import "../../../config"
import "../../../services"
import "../../common"

// The Bluetooth alerts: one pill for a peripheral connecting or
// disconnecting, plus one for a connected device running low on battery
// (headphones, mice, ...). The connect/disconnect alert is one alert for the
// whole phenomenon — the card picks its look from the connection state — and
// the device-low alert is separate, since it is a device-level condition
// rather than a connection transition. One view owns the family because the
// trigger is one address-diff of the connected device set, plus each
// device's BlueZ battery reading. The set at startup is the baseline, never a
// set of connect events
Item {
    id: root

    // address -> name, icon and battery of each connected device. Reading
    // battery here makes the binding follow batteryChanged on the devices
    readonly property var snapshot: {
        const map = {};
        for (const device of BluetoothService.connectedDevices) {
            map[device.address] = {
                name: device.name || device.deviceName || "Bluetooth device",
                icon: device.icon || "",
                available: device.batteryAvailable,
                battery: device.battery,
            };
        }
        return map;
    }

    property var previous: null

    // Per-address hysteresis: a low battery fires once, then re-arms once
    // the device has charged a few points back above the threshold
    property var lowArmed: ({})

    property string connectedName: ""
    property string disconnectedName: ""
    property string lowName: ""
    property string lowPercent: ""

    // The alert's current look: the live connection state unless overridden
    readonly property bool connected: {
        if (root.stateOverride !== "")
            return root.stateOverride === "connected";
        const map = root.snapshot;
        for (const address in map)
            return true;
        return false;
    }

    // Empty means "follow the live state"; a value forces the alert's look
    property string stateOverride: ""

    function reconcile() {
        const now = root.snapshot;

        if (root.previous === null) {
            root.previous = now;
            return;
        }

        const before = root.previous;

        for (const address in now) {
            if (address in before)
                continue;

            root.connectedName = now[address].name;
            AlertService.beginClose("bluetooth");
            AlertService.push("bluetooth");
        }

        for (const address in before) {
            if (address in now)
                continue;

            root.disconnectedName = before[address].name;
            // A device going away makes its connection and low battery
            // cards stale; a later reconnect is a fresh event
            AlertService.beginClose("bluetooth");
            AlertService.beginClose("bluetooth-device-low");
            delete root.lowArmed[address];
            AlertService.push("bluetooth");
        }

        let anyLow = false;

        for (const address in now) {
            const device = now[address];
            if (!device.available || device.battery <= 0)
                continue;

            const level = device.battery;
            if (level <= Config.bluetoothLowLevel)
                anyLow = true;

            if (level <= Config.bluetoothLowLevel && root.lowArmed[address] !== false) {
                root.lowArmed[address] = false;
                root.lowName = device.name;
                root.lowPercent = Math.round(level * 100) + "%";
                AlertService.push("bluetooth-device-low");
            } else if (level > Config.bluetoothLowLevel + 0.05) {
                root.lowArmed[address] = true;
            }
        }

        if (!anyLow)
            AlertService.beginClose("bluetooth-device-low");

        root.previous = now;
    }

    onSnapshotChanged: root.reconcile()

    // The connected card content: one component, connected or disconnected
    // look, picked by the connection state
    Component {
        id: bluetoothCard

        RowLayout {
            spacing: 8

            Icon {
                name: root.connected ? "bluetooth" : "bluetooth-off"
                size: 16
                color: root.connected ? Config.greenColor : Config.dangerColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: root.connected ? "Connected" : "Disconnected"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                wrapMode: Text.NoWrap
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: root.connected ? root.connectedName : root.disconnectedName
                color: Config.foregroundColor
                opacity: 0.45
                font.pixelSize: 13
                wrapMode: Text.NoWrap
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignRight
                verticalAlignment: Text.AlignVCenter
                Layout.fillWidth: true
            }
        }
    }

    Component {
        id: lowCard

        RowLayout {
            spacing: 8

            Icon {
                name: "battery-low"
                size: 16
                color: Config.amberColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Battery Low"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                wrapMode: Text.NoWrap
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: root.lowName + " · " + root.lowPercent
                color: Config.foregroundColor
                opacity: 0.45
                font.pixelSize: 13
                wrapMode: Text.NoWrap
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignRight
                verticalAlignment: Text.AlignVCenter
                Layout.fillWidth: true
            }
        }
    }

    Component.onCompleted: {
        AlertService.register("bluetooth", bluetoothCard, AlertService.low);
        AlertService.register("bluetooth-device-low", lowCard, AlertService.normal);
    }

    IpcHandler {
        target: "alert-bluetooth"

        // quickshell ipc call alert-bluetooth display "WH-1000XM5" "connected"
        function display(name: string, state: string): void {
            if (state === "disconnected")
                root.disconnectedName = name || "device";
            else
                root.connectedName = name || "device";
            root.stateOverride = state || "";
            AlertService.push("bluetooth");
        }
    }

    IpcHandler {
        target: "alert-bluetooth-device-low"

        // quickshell ipc call alert-bluetooth-device-low display "MX Master" 15
        function display(name: string, percent: int): void {
            root.lowName = name || "device";
            root.lowPercent = (percent > 0 ? percent : 15) + "%";
            AlertService.push("bluetooth-device-low");
        }
    }
}
