import QtQuick
import QtQuick.Layouts
import Quickshell.Io

import "../../../config"
import "../../../services"
import "../../common"

// The battery-connected alert: the pill that pops when the charger is
// plugged in, reading "Charging · 78% · 1h 05m left" off the battery.
// The alert owns both its trigger (the connection transition) and its
// content — the card is just the pill shell hosting the view.
// Unplugging closes it early; the card's own lifespan is the fallback
Item {
    id: root

    // Mirrors the service so the trigger below can watch it change;
    // true only while the battery is actually discharging
    readonly property bool discharging: BatteryService.discharging

    // The level + time-to-full line, dimmed next to the bold title. UPower
    // needs a moment of history before it can estimate the remaining time;
    // until then the percentage stands alone
    function detail() {
        const pct = Math.round(BatteryService.level * 100);
        const seconds = BatteryService.timeToFull;

        if (!seconds || seconds <= 0)
            return pct + "%";

        const h = Math.floor(seconds / 3600);
        const m = Math.floor(seconds % 3600 / 60);
        const time = h > 0
            ? h + "h " + (m < 10 ? "0" : "") + m + "m"
            : m + "m";

        return pct + "% · " + time + " left";
    }

    // The battery-connected alert's card content: a one-liner that fills the shared alert width
    Component {
        id: connectedCard

        RowLayout {
            spacing: 8

            Icon {
                name: "zap"
                size: 16
                color: Config.greenColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Charging"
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
        AlertService.register("battery-connected", connectedCard, AlertService.low)

    // Namespaced under alert- so per-alert targets never collide with
    // other modules or other alerts' subjects (e.g. displays)
    IpcHandler {
        target: "alert-battery-connected"

        // quickshell ipc call alert-battery-connected display
        function display(): void {
            AlertService.push("battery-connected");
        }
    }

    // Plug and unplug transitions pass through parking states — Unknown,
    // PendingCharge, FullyCharged — so the trigger keys off "on battery
    // vs on AC" (discharging), not off the Charging state. Fire once per
    // charger connection: when the charger takes over from the battery
    // (Discharging → anything). A charge pause leaves the card alone, and
    // a real unplug closes a showing card since it is no longer true.
    // Starting up already charging is not a plug event
    property bool wasOnBattery: BatteryService.discharging

    onDischargingChanged: {
        const onBattery = BatteryService.discharging;

        if (onBattery) {
            // charger pulled: a showing charging alert is no longer true
            AlertService.beginClose("battery-connected");
        } else if (root.wasOnBattery) {
            AlertService.push("battery-connected");
        }

        root.wasOnBattery = onBattery;
    }
}
