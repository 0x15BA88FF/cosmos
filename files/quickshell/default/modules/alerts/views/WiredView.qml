import QtQuick
import QtQuick.Layouts
import Quickshell.Io

import "../../../config"
import "../../../services"
import "../../common"

// The Ethernet alert: pills that pop when a wired link is plugged in or
// pulled. One alert for the whole phenomenon — the card picks its look from
// the link state (plugged vs unplugged) — because the two are mutually
// exclusive physical states. The trigger is the physical link, not the IP
// connection — NetworkManager can take a moment to get a lease, but the
// cable event is immediate. The link state at startup is the baseline, never
// an event
Item {
    id: root

    readonly property bool link: NetworkService.wiredLink

    // Empty means "follow the physical link"; a value forces the alert's
    // look (e.g. from IPC) until the physical state takes over again
    property string stateOverride: ""

    // The alert's current look: the physical link unless overridden
    readonly property bool linked: root.stateOverride !== "" ? root.stateOverride === "plugged" : root.link

    // Last interface seen with a link, kept so the unplug card can still
    // name it after the device is gone
    property string interfaceName: ""
    property int linkSpeed: 0

    property bool seeded: false
    property bool wasLinked: false

    function refreshDevice() {
        const device = NetworkService.wiredLinkDevice;
        if (!device)
            return;

        root.interfaceName = device.name || root.interfaceName;
        root.linkSpeed = device.linkSpeed || 0;
    }

    function detail() {
        const iface = root.interfaceName || "";

        // Only a live link has a speed worth naming; the unplug card just
        // remembers which interface went away
        if (!root.linked || root.linkSpeed <= 0)
            return iface;

        const speed = root.linkSpeed >= 1000
            ? (root.linkSpeed / 1000) + "G"
            : root.linkSpeed + "M";

        return iface ? iface + " · " + speed : speed;
    }

    function pushAlert() {
        AlertService.push("ethernet");
    }

    onLinkChanged: {
        const now = root.link;

        if (!root.seeded) {
            root.seeded = true;
            root.wasLinked = now;
            if (now)
                root.refreshDevice();
            return;
        }

        if (now === root.wasLinked)
            return;

        root.wasLinked = now;
        root.pushAlert();
    }

    // The wired card content: one component, two looks — plugged or
    // unplugged — picked by the link state
    Component {
        id: ethernetCard

        RowLayout {
            spacing: 8

            Icon {
                name: root.linked ? "ethernet-port" : "unplug"
                size: 16
                color: root.linked ? Config.blueColor : Config.dangerColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Ethernet"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                wrapMode: Text.NoWrap
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: root.detail()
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
        AlertService.register("ethernet", ethernetCard, AlertService.low);
    }

    IpcHandler {
        target: "alert-ethernet"

        // quickshell ipc call alert-ethernet display "enp2s0" "unplugged"
        function display(iface: string, state: string): void {
            root.interfaceName = iface || root.interfaceName || "wired";
            root.stateOverride = state || "";
            AlertService.push("ethernet");
        }
    }
}
