import QtQuick
import QtQuick.Layouts
import Quickshell.Io

import "../../../config"
import "../../../services"
import "../../common"

// The Bluetooth alerts: pills for a peripheral connecting or disconnecting,
// and for a connected device running low on battery (headphones, mice, ...).
// One view owns the family because the trigger is one address-diff of the
// connected device set, plus each device's BlueZ battery reading. The set at
// startup is the baseline, never a set of connect events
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
            AlertService.beginClose("bluetooth-disconnected");
            AlertService.push("bluetooth-connected");
        }

        for (const address in before) {
            if (address in now)
                continue;

            root.disconnectedName = before[address].name;
            // A device going away makes its connection and low battery
            // cards stale; a later reconnect is a fresh event
            AlertService.beginClose("bluetooth-connected");
            AlertService.beginClose("bluetooth-device-low");
            delete root.lowArmed[address];
            AlertService.push("bluetooth-disconnected");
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

    // The connected card content
    Component {
        id: connectedCard

        RowLayout {
            spacing: 8

            Icon {
                name: "bluetooth"
                size: 16
                color: Config.greenColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Bluetooth Connected"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: root.connectedName || "device"
                color: Config.foregroundColor
                opacity: 0.45
                font.pixelSize: 13
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignRight
                verticalAlignment: Text.AlignVCenter
                Layout.fillWidth: true
            }
        }
    }

    Component {
        id: disconnectedCard

        RowLayout {
            spacing: 8

            Icon {
                name: "bluetooth-off"
                size: 16
                color: Config.dangerColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Bluetooth Disconnected"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: root.disconnectedName || "device"
                color: Config.foregroundColor
                opacity: 0.45
                font.pixelSize: 13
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
                text: "Device Battery Low"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: root.lowName + " · " + root.lowPercent
                color: Config.foregroundColor
                opacity: 0.45
                font.pixelSize: 13
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignRight
                verticalAlignment: Text.AlignVCenter
                Layout.fillWidth: true
            }
        }
    }

    Component.onCompleted: {
        AlertService.register("bluetooth-connected", connectedCard, AlertService.low);
        AlertService.register("bluetooth-disconnected", disconnectedCard, AlertService.low);
        AlertService.register("bluetooth-device-low", lowCard, AlertService.normal);
    }

    IpcHandler {
        target: "alert-bluetooth-connected"

        // quickshell ipc call alert-bluetooth-connected display "WH-1000XM5"
        function display(name: string): void {
            root.connectedName = name || "device";
            AlertService.push("bluetooth-connected");
        }
    }

    IpcHandler {
        target: "alert-bluetooth-disconnected"

        // quickshell ipc call alert-bluetooth-disconnected display "WH-1000XM5"
        function display(name: string): void {
            root.disconnectedName = name || "device";
            AlertService.push("bluetooth-disconnected");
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
