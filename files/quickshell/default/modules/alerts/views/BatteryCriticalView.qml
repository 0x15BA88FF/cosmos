import QtQuick
import QtQuick.Layouts
import Quickshell.Io

import "../../../config"
import "../../../services"
import "../../common"

// The critical-battery alert: the pill that pops once when the level
// crosses down through Config.batteryCriticalLevel while discharging.
// Critical priority so it preempts whatever is stacked; re-arms with
// hysteresis once the level climbs back above the threshold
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

    // The critical-battery alert's card content: a one-liner that fills the shared alert width
    Component {
        id: criticalCard

        RowLayout {
            spacing: 8

            Icon {
                name: "battery-warning"
                size: 16
                color: Config.dangerColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Critical Battery"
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
        AlertService.register("battery-critical", criticalCard, AlertService.critical)

    // Namespaced under alert- so per-alert targets never collide with
    // other modules or other alerts' subjects
    IpcHandler {
        target: "alert-battery-critical"

        // quickshell ipc call alert-battery-critical display
        function display(): void {
            AlertService.push("battery-critical");
        }
    }

    // Armed only above the threshold: no alert fires if the shell starts
    // below it (that state is not an event). Fires once on the downward
    // crossing while discharging; re-arms 3 points back up so hovering
    // around the threshold fires once, not continuously
    property bool armed: root.level > Config.batteryCriticalLevel

    onLevelChanged: {
        if (root.level > Config.batteryCriticalLevel + 0.03) {
            root.armed = true;
        } else if (root.discharging && root.level <= Config.batteryCriticalLevel && root.armed) {
            AlertService.push("battery-critical");
            root.armed = false;
        }
    }

    onDischargingChanged: if (!root.discharging)
        // charger connected: a critical-battery warning is no longer true
        AlertService.beginClose("battery-critical")
}
