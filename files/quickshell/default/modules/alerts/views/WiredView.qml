import QtQuick
import QtQuick.Layouts
import Quickshell.Io

import "../../../config"
import "../../../services"
import "../../common"

// The Ethernet alerts: pills that pop when a cable is plugged in or pulled.
// The trigger is the physical link, not the IP connection — NetworkManager
// can take a moment to get a lease, but the cable event is immediate. The
// link state at startup is the baseline, never an event
Item {
    id: root

    readonly property bool link: NetworkService.wiredLink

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
        let text = root.interfaceName || "wired connection";
        if (root.linkSpeed > 0)
            text += " · " + root.linkSpeed + " Mb/s";
        return text;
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

        if (now) {
            root.refreshDevice();
            AlertService.push("ethernet-plugged");
        } else {
            AlertService.push("ethernet-unplugged");
        }
    }

    // The cable-plugged card content
    Component {
        id: pluggedCard

        RowLayout {
            spacing: 8

            Icon {
                name: "ethernet-port"
                size: 16
                color: Config.blueColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Ethernet Plugged"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: root.detail()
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
        id: unpluggedCard

        RowLayout {
            spacing: 8

            Icon {
                name: "unplug"
                size: 16
                color: Config.dangerColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Ethernet Unplugged"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: root.detail()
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
        AlertService.register("ethernet-plugged", pluggedCard, AlertService.low);
        AlertService.register("ethernet-unplugged", unpluggedCard, AlertService.low);
    }

    IpcHandler {
        target: "alert-ethernet-plugged"

        // quickshell ipc call alert-ethernet-plugged display "enp2s0"
        function display(iface: string): void {
            root.interfaceName = iface || root.interfaceName || "wired connection";
            AlertService.push("ethernet-plugged");
        }
    }

    IpcHandler {
        target: "alert-ethernet-unplugged"

        // quickshell ipc call alert-ethernet-unplugged display "enp2s0"
        function display(iface: string): void {
            root.interfaceName = iface || root.interfaceName || "wired connection";
            AlertService.push("ethernet-unplugged");
        }
    }
}
