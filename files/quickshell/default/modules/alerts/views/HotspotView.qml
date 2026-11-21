import QtQuick
import QtQuick.Layouts
import Quickshell.Io

import "../../../config"
import "../../../services"
import "../../common"

// The connection-sharing alerts: pills for this machine acting as a Wi-Fi
// hotspot and for a metered connection being active. Both are states read
// from the network service — starting a hotspot from the island, nmcli or a
// phone tether plugged into USB all arrive here the same way
Item {
    id: root

    readonly property bool hotspot: NetworkService.hotspotActive
    readonly property bool metered: NetworkService.metered

    property bool hotspotSeeded: false
    property bool wasHotspot: false
    property bool meteredSeeded: false
    property bool wasMetered: false

    onHotspotChanged: {
        const now = root.hotspot;

        if (!root.hotspotSeeded) {
            root.hotspotSeeded = true;
            root.wasHotspot = now;
            return;
        }

        if (now === root.wasHotspot)
            return;

        root.wasHotspot = now;

        if (now)
            AlertService.push("hotspot-active");
        else
            AlertService.beginClose("hotspot-active");
    }

    onMeteredChanged: {
        const now = root.metered;

        if (!root.meteredSeeded) {
            root.meteredSeeded = true;
            root.wasMetered = now;
            return;
        }

        if (now === root.wasMetered)
            return;

        root.wasMetered = now;

        if (now)
            AlertService.push("metered-active");
        else
            AlertService.beginClose("metered-active");
    }

    Component {
        id: hotspotCard

        RowLayout {
            spacing: 8

            Icon {
                name: "radio-tower"
                size: 16
                color: Config.blueColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Hotspot Active"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: "network shared with other devices"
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
        id: meteredCard

        RowLayout {
            spacing: 8

            Icon {
                name: "gauge"
                size: 16
                color: Config.amberColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Metered Connection"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: "data usage may be limited"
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
        AlertService.register("hotspot-active", hotspotCard, AlertService.normal);
        AlertService.register("metered-active", meteredCard, AlertService.normal);
    }

    IpcHandler {
        target: "alert-hotspot-active"

        // quickshell ipc call alert-hotspot-active display
        function display(): void { AlertService.push("hotspot-active"); }
    }

    IpcHandler {
        target: "alert-metered-active"

        // quickshell ipc call alert-metered-active display
        function display(): void { AlertService.push("metered-active"); }
    }
}
