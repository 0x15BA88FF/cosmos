pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Networking
import QtQuick

Singleton {
    id: root

    readonly property bool wifiEnabled: Networking.wifiEnabled && Networking.wifiHardwareEnabled

    // Whether this machine has a Wi-Fi radio at all, so a control can hide
    // itself rather than offering a switch that cannot move. Two ways it can
    // be absent: no Wi-Fi device is present (a desktop on ethernet), or the
    // radio is hard-blocked by a hardware switch — `wifiHardwareEnabled` is
    // read-only for exactly that reason, and software cannot bring it back.
    readonly property bool wifiPresent: Networking.wifiHardwareEnabled
        && root.wifiDevices.length > 0

    readonly property var wifiDevices: Networking.devices.values.filter(
        device => device.type === DeviceType.Wifi
    )

    // Switching the radio is native: `Networking.wifiEnabled` is a writable
    // property on Quickshell's networking singleton, so this is a property
    // write and not an `nmcli radio wifi off` subprocess. The read above
    // additionally ANDs in the hardware block, which is why the setter writes
    // the underlying property rather than going through it.
    function setWifiEnabled(on: bool): void {
        if (!Networking.wifiHardwareEnabled)
            return;

        Networking.wifiEnabled = on === true;
    }

    function toggleWifi(): void {
        root.setWifiEnabled(!root.wifiEnabled);
    }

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

    // The joined network's name, i.e. the SSID. A Wi-Fi `Network`'s `name` is
    // its SSID, so this is just the active one's — named for what a control
    // showing it means by it.
    readonly property string activeSsid: root.activeNetwork
        ? String(root.activeNetwork.name ?? "") : ""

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

    // ---- starting and stopping the hotspot -------------------------------
    //
    // The one control here that genuinely has no native path. Quickshell's
    // networking API reports a device's mode but cannot *set* it: there is no
    // writable property, and no method on WifiDevice for sharing a connection.
    // So unlike the Wi-Fi radio — a plain property write — this is nmcli, the
    // same tool the metered poll above already shells out to.
    //
    // `nmcli device wifi hotspot` creates the shared connection and brings it
    // up in one call, generating an SSID and a WPA key if none is configured.
    // Those defaults are NetworkManager's, not this shell's: a hotspot needing
    // a particular name or password wants a saved connection, which nmcli will
    // then reuse rather than regenerate.
    //
    // Stopping it brings the connection down by name rather than disconnecting
    // the device. `nmcli device disconnect` would also work, but it marks the
    // device manually-disconnected and blocks autoconnect — so turning the
    // hotspot off would leave the machine off Wi-Fi until something reconnected
    // it by hand. Bringing the connection down lets NetworkManager fall back to
    // the network it was on before, which is what "turn the hotspot off" means.
    //
    // The connection to bring down is whichever one is active on the device in
    // AP mode, looked up at the time rather than assumed to be called
    // "Hotspot": that is only nmcli's default name, and a saved hotspot can be
    // called anything.
    function setHotspotEnabled(on: bool): void {
        const device = root.hotspotDevice;
        if (device === "")
            return;

        if (on === true) {
            hotspot.command = ["nmcli", "device", "wifi", "hotspot", "ifname", device];
            hotspot.running = true;
            return;
        }

        hotspot.command = ["sh", "-c",
            "nmcli -t -f NAME,DEVICE connection show --active"
            + " | awk -F: -v d=\"$1\" '$2 == d { print $1; exit }'"
            + " | while IFS= read -r name; do nmcli connection down \"$name\"; done",
            "sh", device];
        hotspot.running = true;
    }

    function toggleHotspot(): void {
        root.setHotspotEnabled(!root.hotspotActive);
    }

    // The interface to run the hotspot on: the one already in AP mode while it
    // is up, else the first Wi-Fi device. Empty on a machine with no Wi-Fi,
    // which is what makes the control hide rather than run nmcli against
    // nothing.
    readonly property string hotspotDevice: {
        const devices = root.wifiDevices;
        for (let i = 0; i < devices.length; i++) {
            if (devices[i].mode === WifiDeviceMode.AccessPoint)
                return String(devices[i].name ?? "");
        }
        return devices.length > 0 ? String(devices[0].name ?? "") : "";
    }

    // Hotspot failures are worth seeing: unlike the rfkill call in
    // BluetoothService — a no-op when nothing is blocked — this one either
    // brings a network up or does not, and "nothing happened" is otherwise
    // indistinguishable from a missing driver or a refused policy.
    Process {
        id: hotspot

        stderr: StdioCollector {
            onStreamFinished: if (text.trim() !== "")
                console.warn("hotspot:", text.trim())
        }
    }

    // Real network actions, as opposed to the `network-sim` simulations below.
    // The hotspot is otherwise only reachable by clicking its tile, and it is
    // the one control here that shells out, so being able to drive it — and to
    // read which interface it resolved — from a script is worth the handler:
    //
    //   quickshell ipc call network hotspot true
    //   quickshell ipc call network state
    IpcHandler {
        target: "network"

        function hotspot(on: bool): void { root.setHotspotEnabled(on); }
        function toggleHotspot(): void { root.toggleHotspot(); }

        function state(): string {
            return JSON.stringify({
                wifi: { present: root.wifiPresent, enabled: root.wifiEnabled },
                ssid: root.activeSsid,
                hotspot: { active: root.hotspotActive, device: root.hotspotDevice }
            });
        }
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
