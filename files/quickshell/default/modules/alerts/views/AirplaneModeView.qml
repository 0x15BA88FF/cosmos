import QtQuick
import Quickshell.Io

import "../../../config"
import "../../../services"
import "../../common"

// The airplane-mode alert: one card whose content follows the live state, so
// switching airplane mode on and off updates the same alert instead of
// stacking an on card and an off card. The state is derived from Wi-Fi, wired
// and Bluetooth, so this fires whether airplane mode was switched from the
// island, a keybind or a shell command. The startup state is the baseline,
// never an event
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
        AlertService.push("airplane");
    }

    Component {
        id: airplaneCard

        StateCard {
            active: root.active
            icon: "plane"
            activeIcon: "plane"
            inactiveIcon: "plane-takeoff"
            title: "Airplane Mode"
            activeDetail: "wireless radios off"
            inactiveDetail: "wireless radios on"
            activeColor: Config.amberColor
            inactiveColor: Config.greenColor
        }
    }

    Component.onCompleted: {
        AlertService.register("airplane", airplaneCard, AlertService.normal);
    }

    // Legacy per-state targets still drive the one state alert, so existing
    // keybinds and scripts keep working

    IpcHandler {
        target: "alert-airplane-on"

        // quickshell ipc call alert-airplane-on display
        function display(): void { AlertService.push("airplane"); }
    }

    IpcHandler {
        target: "alert-airplane-off"

        // quickshell ipc call alert-airplane-off display
        function display(): void { AlertService.push("airplane"); }
    }
}
