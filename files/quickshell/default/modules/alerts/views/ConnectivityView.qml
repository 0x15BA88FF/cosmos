import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts

import "../../../config"
import "../../../services"
import "../../common"

// The connectivity alert: one card for the whole phenomenon, where there
// used to be two.
//
// Joining a network used to pop a Wi-Fi/Ethernet "Connected" card, and then —
// once NetworkManager's own connectivity check landed a moment later — a
// second "Online"/"Captive Portal" card arrived on top of it reporting the
// same event from the other side. Both were always about the one thing that
// just happened; they never disagreed, and a user watching the stack saw two
// pills instead of one every single time. So: one card, with the two facts
// kept apart the way every other alert in this directory keeps its title and
// its detail apart — the kind of connectivity on the left, the link itself
// on the right.
//
// It also now covers what WifiView and WiredView's disconnect cards used to:
// losing the link entirely is "Offline" rather than a vanished card, so a
// drop is still announced — same one card, same two fields, read the other
// way.
//
// A captive portal cannot be solved from the card itself, so clicking one
// while it is showing a portal opens a browser at a plain HTTP page — the
// one thing every portal is built to intercept — which is the one alert
// here with a reason to be clicked at all. Every other tap still dismisses,
// unchanged.
//
// Reads NetworkService only, never nmcli, never a device's own event: the
// first state is the baseline, never an event.
Item {
    id: root

    readonly property bool linked: NetworkService.anyConnected
    readonly property bool portal: NetworkService.captivePortal
    readonly property bool online: NetworkService.internetReachable

    // Which medium is actually up, kept through a drop so an "Offline" card
    // can still say which kind of link went away instead of guessing.
    readonly property string liveMedium: NetworkService.wifiConnected ? "wifi"
        : NetworkService.wiredConnected ? "wired" : ""
    property string medium: ""

    onLiveMediumChanged: {
        if (root.liveMedium !== "")
            root.medium = root.liveMedium;
    }

    readonly property string status: !root.linked ? "offline"
        : root.portal ? "portal"
        : root.online ? "online"
        : "limited"

    property string previous: ""
    property bool seeded: false

    function title(): string {
        if (root.status === "offline")
            return "Offline";
        if (root.status === "online")
            return "Online";
        if (root.status === "portal")
            return "Captive Portal";
        return "No Internet";
    }

    function icon(): string {
        if (root.status === "offline")
            return root.medium === "wifi" ? "wifi-off" : "unplug";
        if (root.status === "online")
            return "cloud";
        if (root.status === "portal")
            return "globe";
        return "cloud-off";
    }

    function iconColor(): color {
        if (root.status === "online")
            return Config.greenColor;
        if (root.status === "offline")
            return Config.dangerColor;
        return Config.amberColor;
    }

    onStatusChanged: {
        const now = root.status;

        if (!root.seeded) {
            root.seeded = true;
            root.previous = now;
            return;
        }

        const before = root.previous;
        root.previous = now;

        if (now === before)
            return;

        AlertService.push("connectivity");
    }

    // A plain HTTP page, which is the one thing every captive portal is
    // built to intercept into its own sign-in page — an HTTPS request just
    // fails closed in front of one instead, with nothing for the portal to
    // rewrite.
    function openPortal(): void {
        Quickshell.execDetached(["xdg-open", "http://neverssl.com/"]);
    }

    // The connectivity card content: one component, looks per status
    Component {
        id: connectivityCard

        RowLayout {
            spacing: 8

            AlertIcon {
                name: root.icon()
                color: root.iconColor()
            }

            Text {
                text: root.title()
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                wrapMode: Text.NoWrap
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card
            // width — the link itself, which used to be its own card's
            // whole title
            Text {
                text: root.linked ? "Connected" : "Disconnected"
                color: Config.foregroundColor
                opacity: 0.45
                font.pixelSize: 13
                wrapMode: Text.NoWrap
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignRight
                verticalAlignment: Text.AlignVCenter
                Layout.fillWidth: true
            }

            // The portal's own gesture, over and above the card's ordinary
            // tap-to-dismiss (AlertCard) — both fire on the same tap, which
            // is right here: there is nothing left to do with a portal card
            // once the browser is up, so it may as well clear itself too.
            TapHandler {
                enabled: root.status === "portal"
                onTapped: root.openPortal()
            }
        }
    }

    Component.onCompleted: {
        AlertService.register("connectivity", connectivityCard, AlertService.normal);
    }

    IpcHandler {
        target: "alert-connectivity"

        // quickshell ipc call alert-connectivity display
        function display(): void { AlertService.push("connectivity"); }
    }
}
