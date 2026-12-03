import QtQuick
import QtQuick.Layouts
import Quickshell.Io

import "../../../config"
import "../../../services"
import "../../common"

// The Wi-Fi alerts: one pill that pops when a wireless connection is made or
// lost. The trigger watches the connected state, so a connection from a
// keybind, nmcli, NetworkManager's autoconnect or a click in the island all
// look the same. The state at startup is the baseline, never an event
Item {
    id: root

    // Empty means "follow the live connection state"; a value forces the
    // alert's look
    property string stateOverride: ""

    readonly property bool connected: root.stateOverride !== "" ? root.stateOverride === "connected" : NetworkService.wifiConnected

    // Name shown on the connected card; kept on the disconnected card so it
    // says which network dropped rather than showing an empty detail line
    property string networkName: ""

    property bool seeded: false
    property bool wasConnected: false

    function currentName() {
        const network = NetworkService.activeNetwork;
        return network ? (network.name || "") : "";
    }

    function pushAlert() {
        AlertService.push("wifi");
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
        root.pushAlert();
    }

    // The Wi-Fi card content: one component, connected or disconnected
    // look, picked by the connection state
    Component {
        id: wifiCard

        RowLayout {
            spacing: 8

            Icon {
                name: root.connected ? "wifi" : "wifi-off"
                size: 16
                color: root.connected ? Config.greenColor : Config.dangerColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: root.connected ? "Connected" : "Disconnected"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                wrapMode: Text.NoWrap
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: root.networkName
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
        AlertService.register("wifi", wifiCard, AlertService.low);
    }

    IpcHandler {
        target: "alert-wifi"

        // quickshell ipc call alert-wifi display "Home Network" "connected"
        function display(name: string, state: string): void {
            root.networkName = name || root.currentName();
            root.stateOverride = state || "";
            AlertService.push("wifi");
        }
    }
}
