import QtQuick
import QtQuick.Layouts
import Quickshell.Io

import "../../../config"
import "../../../services"
import "../../common"

// The lid-closed alert: the pill that pops when the lid is closed —
// usually the last thing on screen before the display shuts off for
// suspend. The alert owns both its trigger (the closing transition) and
// its content — the card is just the pill shell hosting the view.
// Opening the lid closes it early; the card's own lifespan is the fallback
Item {
    id: root

    // Mirrors the service so the trigger below can watch it change
    readonly property bool closed: LidService.closed

    // The lid-closed alert's card content: a one-liner that fills the shared alert width
    Component {
        id: closedCard

        RowLayout {
            spacing: 8

            Icon {
                name: "lid-closed"
                size: 16
                color: Config.amberColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Lid closed"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: "device sleeping"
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

    Component.onCompleted:
        AlertService.register("lid-closed", closedCard, AlertService.normal)

    // Namespaced under alert- so per-alert targets never collide with
    // other modules or other alerts' subjects (e.g. displays)
    IpcHandler {
        target: "alert-lid-closed"

        // quickshell ipc call alert-lid-closed display
        function display(): void {
            AlertService.push("lid-closed");
        }
    }

    // Fire once per lid close: when the lid goes from open to closed.
    // The state at startup is the baseline, never an event — quickshell
    // recovering while the lid already sits closed is not a close.
    // Opening the lid closes a showing card since it is no longer true
    property bool wasClosed: false

    property bool baselineSet: false

    onClosedChanged: {
        const nowClosed = LidService.closed;

        if (!root.baselineSet) {
            root.baselineSet = true;
            root.wasClosed = nowClosed;
            return;
        }

        if (nowClosed && !root.wasClosed) {
            AlertService.push("lid-closed");
        } else if (!nowClosed && root.wasClosed) {
            // lid back up: a showing closed alert is no longer true
            AlertService.beginClose("lid-closed");
        }

        root.wasClosed = nowClosed;
    }
}
