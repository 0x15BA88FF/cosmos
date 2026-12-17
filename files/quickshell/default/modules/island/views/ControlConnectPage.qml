import QtQuick

import "../../../config"
import "../../../services"

// The control centre's **Connect** page: everything this machine talks to the
// outside world with, and nothing else.
//
// Five tiles over an eight-slot page, which is airier than the page beside it
// and deliberately so — this is the page the panel opens on, it is the one
// reached for most, and a category with room is a category that can take the
// next radio without anything being demoted. The old grid's answer to "where
// does a new setting go" was "page three", which is how a screenshot ended up a
// scroll away from a panel that had just opened.
//
// Hardware that is absent keeps its tile rather than losing it: Wi-Fi and
// Bluetooth hold the page's shape and are the clearest place to *say* that a
// radio is missing ("No adapter"), where a page that reflowed around a missing
// adapter would move every tile after it. The tile is inert, not hidden — see
// ControlToggle's signal split for how a dead tile swallows both inputs the
// same way.
//
// It renders service state and owns none of it. The radios are NetworkService's
// and BluetoothService's, airplane mode is RadioService's, the tailnet is
// TailscaleService's; every gesture here calls one of them, which is what makes
// the system the single source of truth — a keybind or another application
// switching a radio moves this page, because there is no local copy for the two
// to disagree about.
Item {
    id: root

    // As tall as the grid's own rows, so the panel ends under the last tile
    // — see the note on ControlTileGrid.implicitHeight for what that replaced.
    implicitHeight: grid.implicitHeight

    // ---- hardware presence ------------------------------------------------

    readonly property bool wifiPresent: NetworkService.wifiPresent
    readonly property bool bluetoothPresent: BluetoothService.adapterPresent

    // The hotspot needs a Wi-Fi interface to run on, and nmcli needs a name for
    // it — so "available" is "we resolved an interface", which is also exactly
    // the condition under which the nmcli call is worth making
    readonly property bool hotspotAvailable:
        root.wifiPresent && NetworkService.hotspotDevice !== ""

    // ---- the status lines -------------------------------------------------
    //
    // Each says the one thing a lit circle could not: what the setting is
    // currently doing, or — when the tile is inert — which of several reasons it
    // cannot be. That is the whole gain of a tile over a bare circle, so a plain
    // "Off" where something more specific is available is a wasted line.

    readonly property string wifiStatus: {
        if (!root.wifiPresent)
            return "No adapter";
        if (!NetworkService.wifiEnabled)
            return "Off";
        if (NetworkService.activeSsid !== "")
            return NetworkService.activeSsid;
        return "Not connected";
    }

    readonly property string bluetoothStatus: {
        if (!root.bluetoothPresent)
            return "No adapter";
        if (!BluetoothService.enabled)
            return "Off";

        const devices = BluetoothService.connectedDevices;
        if (devices.length === 0)
            return "On";

        // One device is worth naming — it is almost always a headset, and the
        // name is the useful fact. Several are worth counting, because three
        // truncated names in an 11px line say less than "3 devices".
        if (devices.length === 1)
            return String(devices[0].deviceName || devices[0].name || "1 device");

        return devices.length + " devices";
    }

    readonly property string hotspotStatus: {
        if (!root.hotspotAvailable)
            return "No adapter";
        return NetworkService.hotspotActive ? "On" : "Off";
    }

    readonly property string airplaneStatus: {
        if (!RadioService.available)
            return "No radios";
        return RadioService.active ? "On" : "Off";
    }

    // The four reasons Tailscale cannot be used, then what it is doing.
    //
    // Shorter than the catalogue node's tooltip on purpose: that one has a whole
    // row's width and says the tailnet name, the peer count and the exit node at
    // once, where this is an 11px line that elides. So it picks the single most
    // useful fact — the peers, which is what tells a connection that works apart
    // from one that merely says Running.
    readonly property string tailscaleStatus: {
        if (!ToolsService.has("tailscale"))
            return "Not installed";
        if (!TailscaleService.available)
            return "Daemon not running";
        if (TailscaleService.needsLogin)
            return "Not logged in";
        if (TailscaleService.denied)
            return TailscaleService.operatorUser === ""
                ? "No operator set" : "Not the operator";
        if (TailscaleService.pending)
            return "…";
        if (!TailscaleService.connected)
            return "Off";

        if (TailscaleService.exitNode !== "")
            return "via " + TailscaleService.exitNode;

        return TailscaleService.peersOnline + " peers";
    }

    ControlTileGrid {
        id: grid

        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right

        ControlToggle {
            x: grid.cellX(0); y: grid.cellY(0)
            width: grid.cellWidth

            icon: "wifi"
            offIcon: "wifi-off"
            label: "Wi-Fi"
            status: root.wifiStatus
            active: NetworkService.wifiEnabled
            interactive: root.wifiPresent

            // Routed through RadioService rather than NetworkService: switching
            // a radio *on* is also the gesture that cancels airplane mode, and
            // that rule belongs to whoever performs the gesture.
            onActivated: RadioService.toggleWifi()

            // The networks in range, as the panel's second level. The body
            // switches the radio and the chevron picks what to be on — which is
            // the split every other tile with a level behind it has, and the
            // reason this tile needed one: "turn Wi-Fi on" and "get on that
            // network" are two different things and the tile could only do the
            // first.
            hasMore: true
            expanded: ControlService.wifiDetailOpen

            onOptions: ControlService.toggleGroup(ControlService.wifiDetail)
        }

        ControlToggle {
            x: grid.cellX(1); y: grid.cellY(1)
            width: grid.cellWidth

            icon: "bluetooth"
            offIcon: "bluetooth-off"
            label: "Bluetooth"
            status: root.bluetoothStatus
            active: BluetoothService.enabled
            interactive: root.bluetoothPresent

            onActivated: RadioService.toggleBluetooth()

            // The devices, as the panel's second level — paired first, then
            // whatever discovery turns up while it is open.
            hasMore: true
            expanded: ControlService.bluetoothDetailOpen

            onOptions: ControlService.toggleGroup(ControlService.bluetoothDetail)
        }

        ControlToggle {
            x: grid.cellX(2); y: grid.cellY(2)
            width: grid.cellWidth

            // No "off" variant of this glyph exists in the icon set, and none is
            // needed: the circle's fill carries on/off for every tile, and the
            // crossed-out Wi-Fi and Bluetooth glyphs are an extra rather than
            // the only signal.
            icon: "radio-tower"
            label: "Hotspot"
            status: root.hotspotStatus
            active: NetworkService.hotspotActive
            interactive: root.hotspotAvailable

            onActivated: NetworkService.toggleHotspot()
        }

        ControlToggle {
            x: grid.cellX(3); y: grid.cellY(3)
            width: grid.cellWidth

            icon: "plane"
            label: "Airplane"
            status: root.airplaneStatus
            active: RadioService.active
            interactive: RadioService.available

            // The warning accent rather than the island's usual active white:
            // airplane mode is the one toggle here that switches *other*
            // controls off, and that is worth distinguishing from a radio simply
            // being on.
            activeColor: Config.amberColor

            onActivated: RadioService.toggle()
        }

        ControlToggle {
            x: grid.cellX(4); y: grid.cellY(4)
            width: grid.cellWidth

            icon: "tailscale"
            label: "Tailscale"
            status: root.tailscaleStatus
            active: TailscaleService.connected

            // Three different reasons it cannot be clicked, and the status line
            // names which: no daemon, nobody logged in, or this user is not the
            // operator tailscaled takes orders from.
            interactive: TailscaleService.available
                && !TailscaleService.needsLogin
                && !TailscaleService.denied

            onActivated: TailscaleService.toggle()
        }
    }
}
