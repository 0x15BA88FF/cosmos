import QtQuick
import QtQuick.Layouts
import Quickshell.Io

import "../../../config"
import "../../../services"
import "../../common"

// The low-battery alert: the pill that pops once when the level crosses
// down through Config.batteryLowLevel while discharging. Re-arms with
// hysteresis once the level climbs back above the threshold, so boundary
// hover doesn't spam
Item {
    id: root

    readonly property real level: BatteryService.level
    readonly property bool discharging: BatteryService.discharging

    // The level + time-to-empty line, dimmed next to the bold title
    function detail() {
        const pct = Math.round(BatteryService.level * 100);
        const seconds = BatteryService.timeToEmpty;

        if (!seconds || seconds <= 0)
            return pct + "%";

        const h = Math.floor(seconds / 3600);
        const m = Math.floor(seconds % 3600 / 60);
        const time = h > 0
            ? h + "h " + (m < 10 ? "0" : "") + m + "m"
            : m + "m";

        return pct + "% · " + time + " left";
    }

    // The low-battery alert's card content: a one-liner that fills the shared alert width
    Component {
        id: lowCard

        RowLayout {
            spacing: 8

            Icon {
                name: "battery-low"
                size: 16
                color: Config.amberColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Low Battery"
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
        AlertService.register("battery-low", lowCard, AlertService.normal)

    // Namespaced under alert- so per-alert targets never collide with
    // other modules or other alerts' subjects
    IpcHandler {
        target: "alert-battery-low"

        // quickshell ipc call alert-battery-low display
        function display(): void {
            AlertService.push("battery-low");
        }
    }

    // Armed only above the threshold: no alert fires if the shell starts
    // below it (that state is not an event). Fires once on the downward
    // crossing while discharging; re-arms 3 points back up so hovering
    // around the threshold fires once, not continuously
    property bool armed: root.level > Config.batteryLowLevel

    onLevelChanged: {
        if (root.level > Config.batteryLowLevel + 0.03) {
            root.armed = true;
        } else if (root.discharging && root.level <= Config.batteryLowLevel && root.armed) {
            AlertService.push("battery-low");
            root.armed = false;
        }
    }

    onDischargingChanged: if (!root.discharging)
        // charger connected: a low-battery warning is no longer true
        AlertService.beginClose("battery-low")
}
