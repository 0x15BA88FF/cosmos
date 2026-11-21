import QtQuick
import QtQuick.Layouts
import Quickshell.Io

import "../../../config"
import "../../../services"
import "../../common"

// The charge-limit alert: the pill that pops once per charge session when
// the level reaches Config.chargeLimit while on AC. Informational — the
// shell does not enforce the limit, it only reports the crossing. Re-arms
// when the charger is pulled
Item {
    id: root

    readonly property real level: BatteryService.level
    readonly property bool discharging: BatteryService.discharging

    // Disabled when the limit is 0 or 1: it can never meaningfully cross
    readonly property bool enabled: Config.chargeLimit > 0 && Config.chargeLimit < 1

    // The level line, dimmed next to the bold title
    function detail() {
        return Math.round(BatteryService.level * 100) + "% reached";
    }

    // The charge-limit alert's card content: a one-liner that fills the shared alert width
    Component {
        id: limitCard

        RowLayout {
            spacing: 8

            Icon {
                name: "battery-medium"
                size: 16
                color: Config.blueColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Charge Limit"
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
        AlertService.register("battery-limit", limitCard, AlertService.low)

    // Namespaced under alert- so per-alert targets never collide with
    // other modules or other alerts' subjects
    IpcHandler {
        target: "alert-battery-limit"

        // quickshell ipc call alert-battery-limit display
        function display(): void {
            AlertService.push("battery-limit");
        }
    }

    // Armed below the limit: starting the shell already past it (or with
    // the battery full) is not an event. Fires once when the level
    // reaches the limit on AC; pulling the charger re-arms it for the
    // next session
    property bool armed: root.enabled && root.level < Config.chargeLimit

    onLevelChanged: {
        if (!root.enabled)
            return;

        if (root.discharging) {
            root.armed = true;
        } else if (root.level >= Config.chargeLimit && root.armed) {
            AlertService.push("battery-limit");
            root.armed = false;
        }
    }

    onDischargingChanged: if (root.discharging) {
        // on battery: re-arm, and a showing limit alert is stale
        if (root.enabled)
            root.armed = true;
        AlertService.beginClose("battery-limit");
    }
}
