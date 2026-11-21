pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Networking
import QtQuick

Singleton {
    id: root

    readonly property bool wifiEnabled: Networking.wifiEnabled && Networking.wifiHardwareEnabled

    // Demo overrides for the connectivity alerts: null means "read the real
    // state". Driven over IPC below so every transition can be walked through
    // without unplugging cables or killing the network
    property var simulatedWifi: null
    property var simulatedWired: null
    property var simulatedWiredLink: null
    property var simulatedAirplane: null
    property var simulatedHotspot: null
    property var simulatedMetered: null
    property int simulatedConnectivity: -1

    readonly property bool wifiConnected: simulatedWifi !== null ? simulatedWifi : root.realWifiConnected

    readonly property bool realWifiConnected: {
        const devices = Networking.devices.values;
        for (let i = 0; i < devices.length; i++) {
            const device = devices[i];
            if (device.type === DeviceType.Wifi && device.connected)
                return true;
        }
        return false;
    }

    // Any activated wired device: real ethernet, a dock, or USB tethering
    // (Android tethering shows up in NetworkManager as a wired interface).
    readonly property var activeWiredDevice: {
        const devices = Networking.devices.values;
        for (let i = 0; i < devices.length; i++) {
            const device = devices[i];
            if (device.type === DeviceType.Wired && device.connected)
                return device;
        }
        return null;
    }

    readonly property bool wiredConnected: simulatedWired !== null ? simulatedWired : root.activeWiredDevice !== null

    // The wired interface with a physical link, even before it has an IP
    // lease; the plug/unplug card reads its name and link speed
    readonly property var wiredLinkDevice: {
        const devices = Networking.devices.values;
        for (let i = 0; i < devices.length; i++) {
            const device = devices[i];
            if (device.type === DeviceType.Wired && (device.hasLink || device.connected))
                return device;
        }
        return null;
    }

    // A wired interface has a physical link (cable / tether host plugged in)
    // even when the connection itself is not up yet. This is the plug/unplug
    // signal: a cable can be in without an IP lease yet
    readonly property bool wiredLink: simulatedWiredLink !== null
        ? simulatedWiredLink
        : root.realWiredLink

    readonly property bool realWiredLink: {
        const devices = Networking.devices.values;
        for (let i = 0; i < devices.length; i++) {
            const device = devices[i];
            if (device.type === DeviceType.Wired && device.hasLink)
                return true;
        }
        return false;
    }

    readonly property bool anyConnected: root.wifiConnected || root.wiredConnected

    readonly property var activeNetwork: {
        const devices = Networking.devices.values;
        for (let i = 0; i < devices.length; i++) {
            const device = devices[i];
            if (device.type !== DeviceType.Wifi)
                continue;

            const networks = device.networks.values;
            for (let j = 0; j < networks.length; j++) {
                if (networks[j].connected)
                    return networks[j];
            }
        }
        return null;
    }

    // NetworkManager's connectivity check is the source of truth for
    // "actually online" vs "connected to a router with no internet":
    // Full means a working route, Portal a captive portal, Limited a link
    // with no upstream, None no network at all
    readonly property int connectivity: simulatedConnectivity >= 0
        ? simulatedConnectivity
        : Networking.connectivity

    readonly property bool internetReachable: root.connectivity === NetworkConnectivity.Full
    readonly property bool captivePortal: root.connectivity === NetworkConnectivity.Portal

    // Connected to something, but NetworkManager says the internet is not
    // reachable. Portal is excluded here: it has its own alert
    readonly property bool noInternet: root.anyConnected
        && root.connectivity !== NetworkConnectivity.Full
        && root.connectivity !== NetworkConnectivity.Unknown
        && root.connectivity !== NetworkConnectivity.Portal

    // Airplane mode is a state, not an action: every radio off and no cable
    // in. The alerts watch this rather than whichever toggle switched it
    readonly property bool airplaneMode: simulatedAirplane !== null
        ? simulatedAirplane
        : !root.wifiEnabled && !root.wiredConnected && !BluetoothService.enabled

    // A wifi device in access-point mode is this machine's hotspot
    readonly property bool hotspotActive: simulatedHotspot !== null
        ? simulatedHotspot
        : root.realHotspot

    readonly property bool realHotspot: {
        const devices = Networking.devices.values;
        for (let i = 0; i < devices.length; i++) {
            const device = devices[i];
            if (device.type === DeviceType.Wifi && device.mode === WifiDeviceMode.AccessPoint)
                return true;
        }
        return false;
    }

    // Metered status lives on NetworkManager connections rather than in
    // Quickshell's network API, so poll nmcli like the other services poll
    // their non-reactive sources. A demo override can drive it over IPC
    property bool meteredFromNm: false

    readonly property bool metered: simulatedMetered !== null ? simulatedMetered : root.meteredFromNm

    Process {
        id: meteredScan

        command: ["sh", "-c", "nmcli -t -f GENERAL.METERED device show 2>/dev/null | grep -q ':yes' && echo yes || echo no"]

        stdout: StdioCollector {
            onStreamFinished: root.meteredFromNm = text.trim() === "yes"
        }
    }

    Timer {
        interval: 5000
        running: true
        repeat: true
        triggeredOnStart: true

        onTriggered: if (!meteredScan.running)
            meteredScan.running = true
    }

    // Connectivity simulation for demoing the alerts without touching the
    // network. `stop` clears every override at once:
    //
    //   quickshell ipc call network-sim connectivity portal
    //   quickshell ipc call network-sim wifi true
    //   quickshell ipc call network-sim stop
    IpcHandler {
        target: "network-sim"

        function connectivity(state: string): void {
            const value = String(state).toLowerCase();
            root.simulatedConnectivity = value === "full" ? NetworkConnectivity.Full
                : value === "portal" ? NetworkConnectivity.Portal
                : value === "limited" ? NetworkConnectivity.Limited
                : value === "none" ? NetworkConnectivity.None
                : NetworkConnectivity.Unknown;
        }

        function wifi(connected: bool): void { root.simulatedWifi = connected; }
        function wired(link: bool): void {
            root.simulatedWired = link;
            root.simulatedWiredLink = link;
        }
        function airplane(on: bool): void { root.simulatedAirplane = on; }
        function hotspot(on: bool): void { root.simulatedHotspot = on; }
        function metered(on: bool): void { root.simulatedMetered = on; }

        function stop(): void {
            root.simulatedWifi = null;
            root.simulatedWired = null;
            root.simulatedWiredLink = null;
            root.simulatedAirplane = null;
            root.simulatedHotspot = null;
            root.simulatedMetered = null;
            root.simulatedConnectivity = -1;
        }
    }
}
