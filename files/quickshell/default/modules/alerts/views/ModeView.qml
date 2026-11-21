import QtQuick
import QtQuick.Layouts
import Quickshell.Io

import "../../../config"
import "../../../services"
import "../../common"

// The mode alerts: gaming mode, night light, always awake and the
// do-not-disturb schedule switching on or off. Every trigger watches the
// resulting state, not the toggle that changed it: the island's buttons,
// an IPC call from a Steam launch script or a DND schedule in a shell
// script all pop the same card. The state at startup is the baseline,
// never an event
Item {
    id: root

    readonly property bool gaming: GamingModeService.active
    readonly property bool nightLight: TogglesService.nightLight
    readonly property bool alwaysAwake: TogglesService.alwaysAwake
    readonly property bool dnd: NotificationService.dnd

    property bool gamingSeeded: false
    property bool wasGaming: false
    property bool nightSeeded: false
    property bool wasNight: false
    property bool awakeSeeded: false
    property bool wasAwake: false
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
        AlertService.push(now ? "gaming-on" : "gaming-off");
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
        AlertService.push(now ? "night-light-on" : "night-light-off");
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
        AlertService.push(now ? "always-awake-on" : "always-awake-off");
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
        AlertService.push(now ? "dnd-started" : "dnd-ended");
    }

    Component {
        id: gamingOnCard

        RowLayout {
            spacing: 8

            Icon {
                name: "gamepad"
                size: 16
                color: Config.greenColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Gaming Mode On"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: "game session active"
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
        id: gamingOffCard

        RowLayout {
            spacing: 8

            Icon {
                name: "gamepad"
                size: 16
                color: Config.blueColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Gaming Mode Off"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: "back to desktop"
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
        id: nightOnCard

        RowLayout {
            spacing: 8

            Icon {
                name: "sunset"
                size: 16
                color: Config.amberColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Night Light On"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: "warm display enabled"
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
        id: nightOffCard

        RowLayout {
            spacing: 8

            Icon {
                name: "sun"
                size: 16
                color: Config.blueColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Night Light Off"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: "normal color temperature"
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
        id: awakeOnCard

        RowLayout {
            spacing: 8

            Icon {
                name: "coffee"
                size: 16
                color: Config.amberColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Always Awake"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: "idle inhibit enabled"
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
        id: awakeOffCard

        RowLayout {
            spacing: 8

            Icon {
                name: "coffee"
                size: 16
                color: Config.blueColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Always Awake Off"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: "idle inhibit disabled"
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
        id: dndStartedCard

        RowLayout {
            spacing: 8

            Icon {
                name: "moon"
                size: 16
                color: Config.amberColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Do Not Disturb"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: "schedule started · notifications silenced"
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
        id: dndEndedCard

        RowLayout {
            spacing: 8

            Icon {
                name: "bell-off"
                size: 16
                color: Config.greenColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Do Not Disturb"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: "schedule ended · notifications resumed"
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
        AlertService.register("gaming-on", gamingOnCard, AlertService.normal);
        AlertService.register("gaming-off", gamingOffCard, AlertService.low);
        AlertService.register("night-light-on", nightOnCard, AlertService.low);
        AlertService.register("night-light-off", nightOffCard, AlertService.low);
        AlertService.register("always-awake-on", awakeOnCard, AlertService.low);
        AlertService.register("always-awake-off", awakeOffCard, AlertService.low);
        AlertService.register("dnd-started", dndStartedCard, AlertService.normal);
        AlertService.register("dnd-ended", dndEndedCard, AlertService.low);
    }

    IpcHandler {
        target: "alert-gaming-on"

        // quickshell ipc call alert-gaming-on display
        function display(): void { AlertService.push("gaming-on"); }
    }

    IpcHandler {
        target: "alert-gaming-off"

        // quickshell ipc call alert-gaming-off display
        function display(): void { AlertService.push("gaming-off"); }
    }

    IpcHandler {
        target: "alert-night-light-on"

        // quickshell ipc call alert-night-light-on display
        function display(): void { AlertService.push("night-light-on"); }
    }

    IpcHandler {
        target: "alert-night-light-off"

        // quickshell ipc call alert-night-light-off display
        function display(): void { AlertService.push("night-light-off"); }
    }

    IpcHandler {
        target: "alert-always-awake-on"

        // quickshell ipc call alert-always-awake-on display
        function display(): void { AlertService.push("always-awake-on"); }
    }

    IpcHandler {
        target: "alert-always-awake-off"

        // quickshell ipc call alert-always-awake-off display
        function display(): void { AlertService.push("always-awake-off"); }
    }

    IpcHandler {
        target: "alert-dnd-started"

        // quickshell ipc call alert-dnd-started display
        function display(): void { AlertService.push("dnd-started"); }
    }

    IpcHandler {
        target: "alert-dnd-ended"

        // quickshell ipc call alert-dnd-ended display
        function display(): void { AlertService.push("dnd-ended"); }
    }
}
