import QtQuick
import QtQuick.Layouts
import Quickshell.Io

import "../../../config"
import "../../../services"
import "../../common"

// The battery alert: one pill for the battery's power state — "Charging"
// while the charger is plugged in, "Disconnected" while it runs off the
// battery. One alert for the whole phenomenon, the card picking its look
// from the state (charging vs on-battery), because the two cannot happen at
// the same time. The trigger watches the on-battery transition, since plug
// and unplug both pass through charging/parking states that are not the
// transition itself. The state at startup is the baseline, never an event
Item {
    id: root

    readonly property bool discharging: BatteryService.discharging

    // The battery alert's card content: one component, charging or
    // on-battery look, picked by the state
    Component {
        id: batteryCard

        RowLayout {
            spacing: 8

            Icon {
                name: root.discharging ? "unplug" : "zap"
                size: 16
                color: root.discharging ? Config.dangerColor : Config.greenColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: root.discharging ? "Disconnected" : "Charging"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                wrapMode: Text.NoWrap
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: detail()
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

    // The level + time-to-empty/full line, dimmed next to the bold title. UPower
    // needs a moment of history before it can estimate the remaining time; until
    // then the percentage stands alone
    function detail() {
        const pct = Math.round(BatteryService.level * 100);
        const seconds = root.discharging ? BatteryService.timeToEmpty : BatteryService.timeToFull;

        if (!seconds || seconds <= 0)
            return pct + "%";

        const h = Math.floor(seconds / 3600);
        const m = Math.floor(seconds % 3600 / 60);
        const time = h > 0
            ? h + "h " + (m < 10 ? "0" : "") + m + "m"
            : m + "m";

        return pct + "% · " + time;
    }

    Component.onCompleted: {
        AlertService.register("battery", batteryCard, AlertService.low);
    }

    IpcHandler {
        target: "alert-battery"

        // quickshell ipc call alert-battery display
        function display(): void { AlertService.push("battery"); }
    }

    // Plug and unplug transitions pass through parking states — Unknown,
    // PendingCharge, FullyCharged — so the trigger keys off "on AC vs on
    // battery" (discharging), not off the Charging state: unplugging from a
    // FullyCharged park must still count. Fire once per power-source change:
    // when the battery takes over from the charger (anything → Discharging)
    // after being on AC, or when the charger hands back (Discharging → AC).
    // A charge pause leaves the card alone, and a real swap closes a showing
    // card since it is no longer true. Starting up already on either state is
    // not an event
    property bool wasOnBattery: BatteryService.discharging

    onDischargingChanged: {
        const onBattery = BatteryService.discharging;

        if (onBattery && !root.wasOnBattery) {
            // charger pulled: battery took over → on-battery look
            AlertService.push("battery");
        } else if (!onBattery && root.wasOnBattery) {
            // charger (re)plugged: back to charging
            AlertService.push("battery");
        }

        root.wasOnBattery = onBattery;
    }
}
