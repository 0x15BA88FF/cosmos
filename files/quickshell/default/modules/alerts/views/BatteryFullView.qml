import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import Quickshell.Services.UPower

import "../../../config"
import "../../../services"
import "../../common"

// The fully-charged alert: the pill that pops once per charge session
// when the battery reaches FullyCharged. Your HP parks in FullyCharged
// and flaps back to Charging while plugged in, so the alert fires on the
// first park of a session only — it re-arms when the charger is pulled,
// not on the flaps
Item {
    id: root

    readonly property bool fullyCharged: BatteryService.present
        && BatteryService.state === UPowerDeviceState.FullyCharged
    readonly property bool discharging: BatteryService.discharging

    // The level line, dimmed next to the bold title; a full battery has
    // no time-to-full left to report, so the percentage stands alone
    function detail() {
        return Math.round(BatteryService.level * 100) + "%";
    }

    // The fully-charged alert's card content: a one-liner that fills the shared alert width
    Component {
        id: fullCard

        RowLayout {
            spacing: 8

            Icon {
                name: "battery-full"
                size: 16
                color: Config.greenColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Fully Charged"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: detail()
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
        AlertService.register("battery-full", fullCard, AlertService.low)

    // Namespaced under alert- so per-alert targets never collide with
    // other modules or other alerts' subjects
    IpcHandler {
        target: "alert-battery-full"

        // quickshell ipc call alert-battery-full display
        function display(): void {
            AlertService.push("battery-full");
        }
    }

    // A session runs from unplugging to reaching full again. Starting the
    // shell already parked in FullyCharged is not an event, so the arm
    // starts false and only a real discharge re-arms it
    property bool armed: false

    onDischargingChanged: if (root.discharging) {
        // on battery: the next park in FullyCharged completes a session
        root.armed = true;
        AlertService.beginClose("battery-full");
    }

    onFullyChargedChanged: if (root.fullyCharged && root.armed) {
        AlertService.push("battery-full");
        root.armed = false;
    }
}
