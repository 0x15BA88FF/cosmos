import QtQuick
import QtQuick.Layouts
import Quickshell.Io

import "../../../config"
import "../../../services"
import "../../common"

// The lid-open alert: the pill that pops when the lid is opened — after
// a resume from suspend this is the shell's first word back. The alert
// owns both its trigger (the opening transition) and its content — the
// card is just the pill shell hosting the view. Closing the lid closes
// it early; the card's own lifespan is the fallback
Item {
    id: root

    // Mirrors the service so the trigger below can watch it change
    readonly property bool open: !LidService.closed

    // The lid-open alert's card content: a one-liner that fills the shared alert width
    Component {
        id: openCard

        RowLayout {
            spacing: 8

            Icon {
                name: "lid-open"
                size: 16
                color: Config.greenColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Lid open"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: "device awake"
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
        AlertService.register("lid-open", openCard, AlertService.normal)

    // Namespaced under alert- so per-alert targets never collide with
    // other modules or other alerts' subjects (e.g. displays)
    IpcHandler {
        target: "alert-lid-open"

        // quickshell ipc call alert-lid-open display
        function display(): void {
            AlertService.push("lid-open");
        }
    }

    // Fire once per lid open: when the lid goes from closed to open.
    // The state at startup is the baseline, never an event — quickshell
    // starting up with the lid already open is not an open. Closing the
    // lid closes a showing card since it is no longer true
    property bool wasOpen: false

    property bool baselineSet: false

    onOpenChanged: {
        const nowOpen = !LidService.closed;

        if (!root.baselineSet) {
            root.baselineSet = true;
            root.wasOpen = nowOpen;
            return;
        }

        if (nowOpen && !root.wasOpen) {
            AlertService.push("lid-open");
        } else if (!nowOpen && root.wasOpen) {
            // lid back down: a showing open alert is no longer true
            AlertService.beginClose("lid-open");
        }

        root.wasOpen = nowOpen;
    }
}
