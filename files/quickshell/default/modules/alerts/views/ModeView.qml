import QtQuick
import Quickshell.Io

import "../../../config"
import "../../../services"
import "../../common"

// The mode alerts: gaming mode, night light, always awake, the closed-lid
// mode and do not disturb
// switching on or off. Each toggle owns one alert, not one per state — the
// card reads the live state, so toggling again updates the same card in
// place instead of stacking its other state as a second alert. Every trigger
// watches the resulting state, not the toggle that changed it: the island's
// buttons, an IPC call from a Steam launch script or a DND schedule in a
// shell script all pop the same card. The state at startup is the baseline,
// never an event
Item {
    id: root

    readonly property bool gaming: GamingModeService.active
    readonly property bool nightLight: TogglesService.nightLight
    readonly property bool alwaysAwake: TogglesService.alwaysAwake
    readonly property bool lidAwake: TogglesService.lidAwake
    readonly property bool dnd: NotificationService.dnd

    property bool gamingSeeded: false
    property bool wasGaming: false
    property bool nightSeeded: false
    property bool wasNight: false
    property bool awakeSeeded: false
    property bool wasAwake: false
    property bool lidSeeded: false
    property bool wasLid: false
    property bool dndSeeded: false
    property bool wasDnd: false

    onGamingChanged: {
        const now = root.gaming;

        if (!root.gamingSeeded) {
            root.gamingSeeded = true;
            root.wasGaming = now;
            return;
        }

        if (now === root.wasGaming)
            return;

        root.wasGaming = now;
        AlertService.push("gaming-mode");
    }

    onNightLightChanged: {
        const now = root.nightLight;

        if (!root.nightSeeded) {
            root.nightSeeded = true;
            root.wasNight = now;
            return;
        }

        if (now === root.wasNight)
            return;

        root.wasNight = now;
        AlertService.push("night-light");
    }

    onAlwaysAwakeChanged: {
        const now = root.alwaysAwake;

        if (!root.awakeSeeded) {
            root.awakeSeeded = true;
            root.wasAwake = now;
            return;
        }

        if (now === root.wasAwake)
            return;

        root.wasAwake = now;
        AlertService.push("always-awake");
    }

    onLidAwakeChanged: {
        const now = root.lidAwake;

        if (!root.lidSeeded) {
            root.lidSeeded = true;
            root.wasLid = now;
            return;
        }

        if (now === root.wasLid)
            return;

        root.wasLid = now;
        AlertService.push("lid-awake");
    }

    onDndChanged: {
        const now = root.dnd;

        if (!root.dndSeeded) {
            root.dndSeeded = true;
            root.wasDnd = now;
            return;
        }

        if (now === root.wasDnd)
            return;

        root.wasDnd = now;
        AlertService.push("do-not-disturb");
    }

    Component {
        id: gamingCard

        StateCard {
            active: root.gaming
            icon: "gamepad"
            title: "Gaming Mode"
            activeDetail: "game session active"
            inactiveDetail: "back to desktop"
            activeColor: Config.greenColor
            inactiveColor: Config.blueColor
        }
    }

    Component {
        id: nightCard

        StateCard {
            active: root.nightLight
            icon: "sunset"
            activeIcon: "sunset"
            inactiveIcon: "sun"
            title: "Night Light"
            activeDetail: "warm display enabled"
            inactiveDetail: "normal color temperature"
            activeColor: Config.amberColor
            inactiveColor: Config.blueColor
        }
    }

    Component {
        id: awakeCard

        StateCard {
            active: root.alwaysAwake
            icon: "coffee"
            title: "Always Awake"
            activeDetail: "idle inhibit enabled"
            inactiveDetail: "idle inhibit disabled"
            activeColor: Config.amberColor
            inactiveColor: Config.blueColor
        }
    }

    Component {
        id: lidCard

        StateCard {
            active: root.lidAwake
            icon: "lid-closed"
            activeIcon: "lid-open"
            inactiveIcon: "lid-closed"
            title: "Closed Lid"
            activeDetail: "stays awake and online"
            inactiveDetail: "suspends as usual"
            activeColor: Config.amberColor
            inactiveColor: Config.blueColor
        }
    }

    Component {
        id: dndCard

        StateCard {
            active: root.dnd
            icon: "moon"
            activeIcon: "moon"
            inactiveIcon: "bell"
            title: "Do Not Disturb"
            activeDetail: "notifications silenced"
            inactiveDetail: "notifications resumed"
            activeColor: Config.amberColor
            inactiveColor: Config.greenColor
        }
    }

    Component.onCompleted: {
        AlertService.register("gaming-mode", gamingCard, AlertService.normal);
        AlertService.register("night-light", nightCard, AlertService.low);
        AlertService.register("always-awake", awakeCard, AlertService.low);
        AlertService.register("lid-awake", lidCard, AlertService.low);
        AlertService.register("do-not-disturb", dndCard, AlertService.normal);
    }

    // Legacy per-state targets still drive the one state alert, so existing
    // keybinds and scripts keep working; both directions show whichever
    // state the toggle is actually in

    IpcHandler {
        target: "alert-gaming-on"

        // quickshell ipc call alert-gaming-on display
        function display(): void { AlertService.push("gaming-mode"); }
    }

    IpcHandler {
        target: "alert-gaming-off"

        // quickshell ipc call alert-gaming-off display
        function display(): void { AlertService.push("gaming-mode"); }
    }

    IpcHandler {
        target: "alert-night-light-on"

        // quickshell ipc call alert-night-light-on display
        function display(): void { AlertService.push("night-light"); }
    }

    IpcHandler {
        target: "alert-night-light-off"

        // quickshell ipc call alert-night-light-off display
        function display(): void { AlertService.push("night-light"); }
    }

    IpcHandler {
        target: "alert-always-awake-on"

        // quickshell ipc call alert-always-awake-on display
        function display(): void { AlertService.push("always-awake"); }
    }

    IpcHandler {
        target: "alert-always-awake-off"

        // quickshell ipc call alert-always-awake-off display
        function display(): void { AlertService.push("always-awake"); }
    }

    IpcHandler {
        target: "alert-dnd-started"

        // quickshell ipc call alert-dnd-started display
        function display(): void { AlertService.push("do-not-disturb"); }
    }

    IpcHandler {
        target: "alert-dnd-ended"

        // quickshell ipc call alert-dnd-ended display
        function display(): void { AlertService.push("do-not-disturb"); }
    }
}
