pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import QtQuick

Singleton {
    id: root

    readonly property var device: UPower.displayDevice

    readonly property bool present: device !== null && device.isPresent

    readonly property bool charging: present && device.state === UPowerDeviceState.Charging

    // Raw device state; Unknown when no battery is present
    readonly property int state: present ? device.state : UPowerDeviceState.Unknown

    // True when running off the battery, i.e. the charger is not
    // connected. Distinct from !charging because plugged-in battery
    // maintenance (HP and friends) parks the device in FullyCharged /
    // PendingCharge for long stretches, which is not a disconnection.
    // While the demo override is active, this follows the simulated
    // on-battery flag instead of the real device
    readonly property bool discharging: simulatedLevel >= 0
        ? simulatedOnBattery
        : state === UPowerDeviceState.Discharging

    // Seconds until the battery is empty while discharging; 0 when
    // unknown. Same fallback as timeToFull: UPower's estimate lags, so
    // derive (energy remaining) / (discharge rate) once the rate is
    // being reported (negative while discharging)
    readonly property int timeToEmpty: {
        if (charging || !discharging)
            return 0;
        if (device.timeToEmpty > 0)
            return device.timeToEmpty;
        if (device.changeRate < 0)
            return Math.round(device.energy / -device.changeRate * 3600);
        return 0;
    }

    // Seconds until the battery is full while charging; 0 when unknown.
    // UPower's own estimate stays 0 until it has enough charge history,
    // so fall back to (energy remaining) / (charge rate) once the rate
    // is being reported
    readonly property int timeToFull: {
        if (!charging)
            return 0;
        if (device.timeToFull > 0)
            return device.timeToFull;
        if (device.changeRate > 0)
            return Math.round((device.energyCapacity - device.energy) / device.changeRate * 3600);
        return 0;
    }

    // Demo override for the battery alerts: when level is set (>= 0), it
    // reports that instead of the real charge and discharging follows the
    // simulated on-battery flag, so the whole alert family — threshold
    // crossings, plug/unplug transitions — can be walked through without
    // touching the hardware. Driven over IPC below; everything reading
    // the service follows along
    property real simulatedLevel: -1

    property bool simulatedOnBattery: false

    readonly property real level: {
        if (root.simulatedLevel >= 0)
            return root.simulatedLevel;
        if (!present)
            return 0;
        const p = device.percentage;
        return p > 1 ? p / 100 : p;
    }

    // Battery simulation IPC for demoing the alerts without waiting for
    // real charge/discharge cycles:
    //
    //   quickshell ipc call battery-sim simulate 0.5 true
    //   quickshell ipc call battery-sim stop
    IpcHandler {
        target: "battery-sim"

        // A negative level clears the override; onBattery drives what
        // discharging reports while the override is active
        function simulate(level: real, onBattery: bool): void {
            root.simulatedOnBattery = onBattery;
            root.simulatedLevel = level < 0 ? -1 : Math.max(0, Math.min(1, level));
        }

        function stop(): void {
            root.simulatedLevel = -1;
        }
    }
}
