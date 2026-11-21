import QtQuick
import QtQuick.Layouts
import Quickshell.Io

import "../../../config"
import "../../../services"
import "../../common"

// The battery-disconnected alert: the pill that pops when the charger is
// pulled, reading "Disconnected · 84% · 2h 15m left" off the battery.
// Mirror of the battery-connected alert: fires once per disconnection —
// charger handing over to the battery — and closes early when the charger
// comes back. The card's own lifespan is the fallback
Item {
    id: root

    readonly property bool discharging: BatteryService.discharging

    // The level + time-to-empty line, dimmed next to the bold title, the
    // battery-connected view's detail in reverse. UPower needs a moment of
    // history before it can estimate the remaining time; until then the
    // percentage stands alone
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

    // The battery-disconnected alert's card content: a one-liner that
    Component {
        id: disconnectedCard

        RowLayout {
            spacing: 8

            Icon {
                name: "unplug"
                size: 16
                color: Config.dangerColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Disconnected"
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
        AlertService.register("battery-disconnected", disconnectedCard, AlertService.low)

    // Namespaced under alert- so per-alert targets never collide with
    // other modules or other alerts' subjects (e.g. displays)
    IpcHandler {
        target: "alert-battery-disconnected"

        // quickshell ipc call alert-battery-disconnected display
        function display(): void {
            AlertService.push("battery-disconnected");
        }
    }

    // Plug and unplug transitions pass through parking states — Unknown,
    // PendingCharge, FullyCharged — so the trigger keys off "on AC vs on
    // battery" (discharging), not off the Charging state: unplugging from
    // a FullyCharged park must still count. Fire once per disconnection:
    // when the battery takes over from the charger (anything →
    // Discharging) after being on AC. Reconnecting closes a showing card
    // since it is no longer true. Starting up already on battery is not
    // an unplug event
    property bool wasConnected: !BatteryService.discharging

    onDischargingChanged: {
        const onBattery = BatteryService.discharging;

        if (onBattery && root.wasConnected) {
            AlertService.push("battery-disconnected");
        } else if (!onBattery) {
            // charger (re)connected: a showing disconnected alert is stale
            AlertService.beginClose("battery-disconnected");
        }

        root.wasConnected = !onBattery;
    }
}
