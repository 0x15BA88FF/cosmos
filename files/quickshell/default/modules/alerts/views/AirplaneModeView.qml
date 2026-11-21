import QtQuick
import QtQuick.Layouts
import Quickshell.Io

import "../../../config"
import "../../../services"
import "../../common"

// The airplane-mode alerts: pills that pop when every radio goes off or
// comes back on. The state is derived from Wi-Fi, wired and Bluetooth, so
// this fires whether airplane mode was switched from the island, a keybind
// or a shell command. The startup state is the baseline, never an event
Item {
    id: root

    readonly property bool active: NetworkService.airplaneMode

    property bool seeded: false
    property bool wasActive: false

    onActiveChanged: {
        const now = root.active;

        if (!root.seeded) {
            root.seeded = true;
            root.wasActive = now;
            return;
        }

        if (now === root.wasActive)
            return;

        root.wasActive = now;
        AlertService.push(now ? "airplane-on" : "airplane-off");
    }

    Component {
        id: onCard

        RowLayout {
            spacing: 8

            Icon {
                name: "plane"
                size: 16
                color: Config.amberColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Airplane Mode On"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: "wireless radios off"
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
        id: offCard

        RowLayout {
            spacing: 8

            Icon {
                name: "plane-takeoff"
                size: 16
                color: Config.greenColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Airplane Mode Off"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: "wireless radios on"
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
        AlertService.register("airplane-on", onCard, AlertService.normal);
        AlertService.register("airplane-off", offCard, AlertService.low);
    }

    IpcHandler {
        target: "alert-airplane-on"

        // quickshell ipc call alert-airplane-on display
        function display(): void { AlertService.push("airplane-on"); }
    }

    IpcHandler {
        target: "alert-airplane-off"

        // quickshell ipc call alert-airplane-off display
        function display(): void { AlertService.push("airplane-off"); }
    }
}
