import QtQuick
import QtQuick.Layouts
import Quickshell.Io

import "../../../config"
import "../../../services"
import "../../common"

// The internet-reachability alerts. A link being up is not the same as
// being online: NetworkManager's connectivity check separates a working
// route (Full) from a captive portal (Portal) and a link with no upstream
// (Limited). This view turns those states into internet cards, always from
// the state itself — never from the action that changed it. The first state
// is the baseline, never an event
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

    function title() {
        if (root.status === "full")
            return "Online";
        if (root.status === "portal")
            return "Captive Portal";
        return "No Internet";
    }

    function detail() {
        if (root.status === "full")
            return "";
        if (root.status === "portal")
            return "sign in";
        return "no upstream";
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

        // One alert for the whole phenomenon: the card renders whatever the
        // current status calls for (portal / limited / full). Offline has
        // nothing to report, so the card closes instead of showing
        if (now === "offline")
            AlertService.beginClose("internet");
        else
            AlertService.push("internet");
    }

    // The internet card content: one component, looks per status
    Component {
        id: internetCard

        RowLayout {
            spacing: 8

            Icon {
                name: root.status === "full" ? "cloud"
                    : root.status === "portal" ? "globe"
                    : "cloud-off"
                size: 16
                color: root.status === "full" ? Config.greenColor : Config.amberColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: root.title()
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
        AlertService.register("internet", internetCard, AlertService.normal);
    }

    IpcHandler {
        target: "alert-internet"

        // quickshell ipc call alert-internet display
        function display(): void { AlertService.push("internet"); }
    }
}
