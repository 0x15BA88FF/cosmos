import QtQuick
import QtQuick.Layouts
import Quickshell.Io

import "../../../config"
import "../../../services"
import "../../common"

// The internet-reachability alerts. A link being up is not the same as
// being online: NetworkManager's connectivity check separates a working
// route (Full) from a captive portal (Portal) and a link with no upstream
// (Limited). This view turns those states into "No Internet", "Captive
// Portal" and "Internet Restored" cards, always from the state itself —
// never from the action that changed it. The first state is the baseline
Item {
    id: root

    readonly property bool portal: NetworkService.captivePortal
    readonly property bool online: NetworkService.internetReachable
    readonly property bool linked: NetworkService.anyConnected

    readonly property string status: root.portal ? "portal"
        : root.online ? "full"
        : root.linked ? "limited"
        : "offline"

    property string previous: ""
    property bool seeded: false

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

        if (now === "offline") {
            // No link: all three cards would be stale
            AlertService.beginClose("internet-lost");
            AlertService.beginClose("captive-portal");
            AlertService.beginClose("internet-restored");
        } else if (now === "portal") {
            AlertService.beginClose("internet-lost");
            AlertService.beginClose("internet-restored");
            AlertService.push("captive-portal");
        } else if (now === "limited") {
            AlertService.beginClose("captive-portal");
            AlertService.beginClose("internet-restored");
            AlertService.push("internet-lost");
        } else if (now === "full") {
            AlertService.beginClose("internet-lost");
            AlertService.beginClose("captive-portal");
            AlertService.push("internet-restored");
        }
    }

    // A captive portal: the network is connected but a sign-in page is
    // intercepting the connectivity check
    Component {
        id: portalCard

        RowLayout {
            spacing: 8

            Icon {
                name: "globe"
                size: 16
                color: Config.amberColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Captive Portal"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: "sign in to get online"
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

    // Connected to a router, but no route to the internet
    Component {
        id: lostCard

        RowLayout {
            spacing: 8

            Icon {
                name: "cloud-off"
                size: 16
                color: Config.amberColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "No Internet"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: "connected, but not online"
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
        id: restoredCard

        RowLayout {
            spacing: 8

            Icon {
                name: "cloud"
                size: 16
                color: Config.greenColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Internet Restored"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: "connection is online"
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
        AlertService.register("captive-portal", portalCard, AlertService.normal);
        AlertService.register("internet-lost", lostCard, AlertService.normal);
        AlertService.register("internet-restored", restoredCard, AlertService.low);
    }

    IpcHandler {
        target: "alert-captive-portal"

        // quickshell ipc call alert-captive-portal display
        function display(): void { AlertService.push("captive-portal"); }
    }

    IpcHandler {
        target: "alert-internet-lost"

        // quickshell ipc call alert-internet-lost display
        function display(): void { AlertService.push("internet-lost"); }
    }

    IpcHandler {
        target: "alert-internet-restored"

        // quickshell ipc call alert-internet-restored display
        function display(): void { AlertService.push("internet-restored"); }
    }
}
