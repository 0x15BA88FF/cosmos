// The failure watcher below is a `Connections` inside an `Instantiator`, i.e. a
// nested component, and it reads `root` — this singleton. Bound makes that
// capture explicit and checkable instead of resolved through the creation
// context at runtime, which is the mechanism behind the delegate warnings
// DI-021 is about. Every model property it reads is declared `required`.
pragma ComponentBehavior: Bound
pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Networking
import QtQml.Models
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

    // ---- the networks in range ---------------------------------------------
    //
    // Everything the Wi-Fi tile's chevron opens: what is in range, which one we
    // are on, and the two calls that join and leave one.
    //
    // **It is all native.** `Networking` publishes a `WifiNetwork` per SSID with
    // a strength, a security type, a `known` flag and `connect()`,
    // `connectWithPsk()`, `disconnect()` and `forget()` on it — so unlike the
    // hotspot above, nothing here shells out to nmcli. The one thing that is not
    // a property write is the *scan*, and that is a property write too.
    //
    // Measured in a nested session against this machine's own radio, which is
    // where the numbers below come from: `signalStrength` is **0..1** and not
    // 0..100 (0.62 for the network this session is on), `security` is the
    // `WifiSecurityType` enum (3 — Wpa2Psk — for every AP in range here), and
    // `nmSettings` is non-empty exactly when `known` is true. NetworkManager
    // already aggregates access points per SSID, so one entry is one name.

    // Whether the radio is actively scanning. Off by default and switched on by
    // the surface that is listing networks — a scan costs the radio a few
    // hundred milliseconds of airtime every few seconds, and nothing should pay
    // that while the pane that reads it is closed.
    //
    // A plain flag rather than a request count: there is one such surface, and
    // a counter would be machinery for a second caller that does not exist
    // (RULES.md L1).
    property bool scanning: false

    onScanningChanged: root.applyScanning()

    function applyScanning(): void {
        for (const device of root.wifiDevices)
            device.scannerEnabled = root.scanning;
    }

    // A Wi-Fi device arriving while the pane is open has to be told as well —
    // `scannerEnabled` is per device and a USB adapter plugged in mid-scan
    // would otherwise sit idle.
    onWifiDevicesChanged: root.applyScanning()

    // Every SSID in range, in the order the picker draws them: the one we are
    // on, then the ones we know, then the rest by strength.
    //
    // Nameless entries are dropped. A hidden network publishes an empty SSID,
    // and a row with no name is one nothing can say anything useful about — it
    // cannot be told apart from the next hidden one, and joining it needs a
    // name typed in, which is a different control from a picker.
    //
    // Deduplicated by name even though NetworkManager already aggregates, and
    // the guard is cheap: two devices (the built-in radio and a USB adapter)
    // each publish their own view of the same airspace, so the *second* device
    // is what would double every row.
    readonly property var networks: {
        const seen = {};
        const list = [];

        for (const device of root.wifiDevices) {
            for (const network of device.networks.values) {
                const name = String(network.name ?? "");
                if (name === "")
                    continue;

                const at = seen[name];
                if (at !== undefined) {
                    // Keep whichever copy says more: connected beats known
                    // beats stronger.
                    const kept = list[at];
                    const better = network.connected
                        || (!kept.connected && network.known && !kept.known)
                        || (!kept.connected && kept.known === network.known
                            && network.signalStrength > kept.signalStrength);

                    if (better)
                        list[at] = network;

                    continue;
                }

                seen[name] = list.length;
                list.push(network);
            }
        }

        list.sort((a, b) => {
            if (a.connected !== b.connected)
                return a.connected ? -1 : 1;
            if (a.known !== b.known)
                return a.known ? -1 : 1;

            return b.signalStrength - a.signalStrength;
        });

        return list;
    }

    // Whether a network needs a passphrase typed in before it can be joined.
    //
    // Three answers, not two, and the third is the reason this is a function on
    // the service rather than a test in the view:
    //
    //  - An open network (or OWE, which encrypts without a credential) joins
    //    with `connect()` and no prompt.
    //  - A PSK network we have never seen needs the passphrase, which is what
    //    `connectWithPsk` is for. One we *know* does not: NetworkManager has
    //    the secret, so `connect()` is enough — and prompting for a password
    //    the system already has is the thing a picker must not do.
    //  - An enterprise network (the EAP types) needs an identity, a method and
    //    often a certificate. `connectWithPsk` cannot express that, so this
    //    shell does not pretend to: a known one connects, an unknown one is
    //    offered as unusable with a line saying why.
    function needsPsk(network): bool {
        if (!network || network.known)
            return false;

        return root.isPskSecurity(network.security);
    }

    function isPskSecurity(security: int): bool {
        return security === WifiSecurityType.Wpa2Psk
            || security === WifiSecurityType.WpaPsk
            || security === WifiSecurityType.Sae
            || security === WifiSecurityType.StaticWep
            || security === WifiSecurityType.DynamicWep;
    }

    function isEnterprise(security: int): bool {
        return security === WifiSecurityType.Wpa2Eap
            || security === WifiSecurityType.WpaEap
            || security === WifiSecurityType.Wpa3SuiteB192
            || security === WifiSecurityType.Leap;
    }

    // Whether this shell can join the network at all, which is what decides
    // whether its row takes input. Enterprise networks we have never seen are
    // the one case that cannot: see `needsPsk`.
    function canJoin(network): bool {
        if (!network)
            return false;

        return network.known || !root.isEnterprise(network.security);
    }

    function isSecured(network): bool {
        if (!network)
            return false;

        return network.security !== WifiSecurityType.Open;
    }

    // ---- joining and leaving ------------------------------------------------
    //
    // Thin on purpose: each is one native call, and what makes them worth
    // having here rather than in the view is that the view then names no
    // NetworkManager concept at all — and that the failure below is captured in
    // one place.

    function connectNetwork(network): void {
        if (!network)
            return;

        root.clearFailure();

        // Switching the radio on is RadioService's gesture, not this one's:
        // joining a network with the radio off is a thing a picker cannot be
        // open to offer, because the list it draws comes from a scan.
        network.connect();
    }

    function connectNetworkWithPsk(network, psk: string): void {
        if (!network || String(psk) === "")
            return;

        root.clearFailure();
        network.connectWithPsk(String(psk));
    }

    function disconnectNetwork(network): void {
        if (network)
            network.disconnect();
    }

    // Drops the saved connection, so the next join asks for the passphrase
    // again. Not guarded by a hold the way the power actions are: it throws
    // away a stored secret and nothing else, and the way back is typing it in
    // — where a reboot is the way back from a reboot.
    function forgetNetwork(network): void {
        if (!network || !network.known)
            return;

        network.forget();
    }

    // ---- why the last attempt failed ----------------------------------------
    //
    // `connectionFailed` is a signal on the network, and a view that listened
    // for it would only hear it while that row's delegate happened to exist —
    // which, in a list that rebuilds on every scan, is not a promise. So the
    // service listens, for every network, and publishes the answer.
    //
    // The *reason* is the whole point. A wrong passphrase is `NoSecrets`, and
    // without it a failed join is indistinguishable from a network that went
    // out of range: both leave the row disconnected with nothing said.
    property string failedSsid: ""
    property int failedReason: -1

    readonly property bool hasFailure: root.failedSsid !== ""

    readonly property string failureText: {
        if (!root.hasFailure)
            return "";

        switch (root.failedReason) {
        case ConnectionFailReason.NoSecrets: return "Wrong password";
        case ConnectionFailReason.WifiAuthTimeout: return "Authentication timed out";
        case ConnectionFailReason.WifiNetworkLost: return "Network went out of range";
        case ConnectionFailReason.WifiClientDisconnected: return "Disconnected";
        case ConnectionFailReason.WifiClientFailed: return "Could not connect";
        }

        return "Could not connect";
    }

    function reportFailure(ssid: string, reason: int): void {
        root.failedSsid = String(ssid);
        root.failedReason = reason;
    }

    function clearFailure(): void {
        root.failedSsid = "";
        root.failedReason = -1;
    }

    // One watcher per network, rebuilt with the list. `Instantiator` rather
    // than a `Repeater` because none of this draws anything, and the watching
    // has to carry on whether or not the pane that lists them is on screen.
    Instantiator {
        model: root.networks

        delegate: Connections {
            required property var modelData

            target: this.modelData

            function onConnectionFailed(reason): void {
                root.reportFailure(String(this.target.name ?? ""), reason);
            }

            // A join that succeeds clears whatever the last one said, so a
            // "Wrong password" from two attempts ago cannot sit under a network
            // that is now up.
            function onConnectedChanged(): void {
                if (this.target.connected
                        && root.failedSsid === String(this.target.name ?? ""))
                    root.clearFailure();
            }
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

        // The picker, driven from a script. Every one of these is a gesture the
        // Wi-Fi tile's chevron offers, and `networks` is how the list it draws is
        // read without the panel being open:
        //
        //   quickshell ipc call network scan true
        //   quickshell ipc call network networks
        //   quickshell ipc call network join "Positive Vibes"
        //   quickshell ipc call network joinWith "Some SSID" "passphrase"
        //
        // Addressed by SSID rather than by index: the list reorders itself as
        // signal strengths move, so an index is a different network a second
        // later.
        function scan(on: bool): void { root.scanning = on; }

        function networks(): string {
            return JSON.stringify(root.networks.map(n => ({
                ssid: n.name,
                strength: Math.round(n.signalStrength * 100),
                security: WifiSecurityType.toString(n.security),
                known: n.known,
                connected: n.connected,
                changing: n.stateChanging,
                needsPsk: root.needsPsk(n),
                canJoin: root.canJoin(n)
            })));
        }

        function find(ssid: string): var {
            const want = String(ssid);
            for (const network of root.networks) {
                if (String(network.name ?? "") === want)
                    return network;
            }
            return null;
        }

        function join(ssid: string): bool {
            const network = this.find(ssid);
            if (network === null || !root.canJoin(network) || root.needsPsk(network))
                return false;

            root.connectNetwork(network);
            return true;
        }

        function joinWith(ssid: string, psk: string): bool {
            const network = this.find(ssid);
            if (network === null)
                return false;

            root.connectNetworkWithPsk(network, psk);
            return true;
        }

        function leave(): bool {
            const network = root.activeNetwork;
            if (!network)
                return false;

            root.disconnectNetwork(network);
            return true;
        }

        function forget(ssid: string): bool {
            const network = this.find(ssid);
            if (network === null || !network.known)
                return false;

            root.forgetNetwork(network);
            return true;
        }

        function state(): string {
            return JSON.stringify({
                wifi: { present: root.wifiPresent, enabled: root.wifiEnabled },
                ssid: root.activeSsid,
                hotspot: { active: root.hotspotActive, device: root.hotspotDevice },
                scanning: root.scanning,
                inRange: root.networks.length,
                failure: root.hasFailure
                    ? { ssid: root.failedSsid, reason: root.failureText } : null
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
