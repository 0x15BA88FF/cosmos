import QtQuick
import QtQuick.Layouts
import Quickshell.Io

import "../../../config"
import "../../../services"
import "../../common"

// The Wi-Fi alerts: pills that pop when a wireless connection is made or
// lost. The trigger watches the connected state, so a connection from a
// keybind, nmcli, NetworkManager's autoconnect or a click in the island all
// look the same. The state at startup is the baseline, never an event
Item {
    id: root

    readonly property bool connected: NetworkService.wifiConnected

    // Name shown on the connected card; kept on the disconnected card so it
    // says which network dropped rather than showing an empty detail line
    property string networkName: ""

    property bool seeded: false
    property bool wasConnected: false

    function currentName() {
        const network = NetworkService.activeNetwork;
        return network ? (network.name || "") : "";
    }

    onConnectedChanged: {
        const now = root.connected;

        if (!root.seeded) {
            root.seeded = true;
            root.wasConnected = now;
            return;
        }

        if (now === root.wasConnected)
            return;

        root.wasConnected = now;

        if (now) {
            root.networkName = root.currentName() || root.networkName;
            AlertService.push("wifi-connected");
        } else {
            AlertService.push("wifi-disconnected");
        }
    }

    // The Wi-Fi connected card content: a one-liner that fills the shared alert width
    Component {
        id: connectedCard

        RowLayout {
            spacing: 8

            Icon {
                name: "wifi"
                size: 16
                color: Config.greenColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Wi-Fi Connected"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: root.networkName || "wireless network"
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
                name: "wifi-off"
                size: 16
                color: Config.dangerColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Wi-Fi Disconnected"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: root.networkName || "wireless network"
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
        AlertService.register("wifi-connected", connectedCard, AlertService.low);
        AlertService.register("wifi-disconnected", disconnectedCard, AlertService.low);
    }

    // Namespaced under alert- so per-alert targets never collide with
    // other modules or other alerts' subjects
    IpcHandler {
        target: "alert-wifi-connected"

        // quickshell ipc call alert-wifi-connected display "Home Network"
        function display(name: string): void {
            root.networkName = name || root.currentName();
            AlertService.push("wifi-connected");
        }
    }

    IpcHandler {
        target: "alert-wifi-disconnected"

        // quickshell ipc call alert-wifi-disconnected display "Home Network"
        function display(name: string): void {
            root.networkName = name || root.currentName();
            AlertService.push("wifi-disconnected");
        }
    }
}
