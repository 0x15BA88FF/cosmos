import QtQuick
import QtQuick.Layouts
import Quickshell.Io

import "../../../config"
import "../../../services"
import "../../common"

// The screen-capture alerts: the pills that pop when a screen cast starts
// ("Screen capture · OBS") and when it ends. Two triggers feed it: the
// pipewire stream published by the xdg-desktop-portal screen cast portal
// (browser shares, meeting apps, portal recorders), and Hyprland's
// screencopy event (OBS's wlrobs source, grim, other wlr-screencopy
// clients). A capture that is already running when the shell starts is the
// baseline, never an event
Item {
    id: root

    readonly property var nodes: CaptureService.screens
    readonly property bool active: CaptureService.screenActive

    // App names read live while sharing; once the stream goes the list
    // empties, so the stop card keeps the last names it saw
    readonly property string names: CaptureService.describe(root.nodes)

    property string lastNames: ""

    onNamesChanged: if (root.names)
        root.lastNames = root.names

    function activeDetail() {
        return root.names || CaptureService.screencastTarget || "screen capture active";
    }

    function inactiveDetail() {
        return root.lastNames || CaptureService.screencastTarget || "screen capture stopped";
    }

    // The screen-sharing alert's card content: a one-liner that fills the shared alert width
    Component {
        id: activeCard

        RowLayout {
            spacing: 8

            Icon {
                name: "screen-share"
                size: 16
                color: Config.blueColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Screen capture"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: root.activeDetail()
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
        id: inactiveCard

        RowLayout {
            spacing: 8

            Icon {
                name: "screen-share-off"
                size: 16
                color: Config.greenColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Screen capture off"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: root.inactiveDetail()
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
        AlertService.register("screen-active", activeCard, AlertService.normal);
        AlertService.register("screen-inactive", inactiveCard, AlertService.low);

        if (CaptureService.ready)
            root.seed();
    }

    // Namespaced under alert- so per-alert targets never collide with
    // other modules or other alerts' subjects
    IpcHandler {
        target: "alert-screen-active"

        // quickshell ipc call alert-screen-active display
        function display(): void {
            AlertService.push("screen-active");
        }
    }

    IpcHandler {
        target: "alert-screen-inactive"

        // quickshell ipc call alert-screen-inactive display
        function display(): void {
            AlertService.push("screen-inactive");
        }
    }

    // The share running when the shell starts is a state, not an event.
    // Seed the baseline once the pipewire graph has settled, then announce
    // only real crossings
    readonly property bool ready: CaptureService.ready

    property bool wasActive: false

    property bool baselineSet: false

    function seed() {
        root.baselineSet = true;
        root.wasActive = root.active;
    }

    function sync() {
        if (!CaptureService.ready) {
            root.baselineSet = false;
            return;
        }

        if (!root.baselineSet) {
            root.seed();
            return;
        }

        if (root.active === root.wasActive)
            return;

        root.wasActive = root.active;

        if (root.active) {
            // Starting again falsifies a showing stop card
            AlertService.beginClose("screen-inactive");
            AlertService.push("screen-active");
        } else {
            AlertService.beginClose("screen-active");
            AlertService.push("screen-inactive");
        }
    }

    onReadyChanged: {
        if (CaptureService.ready)
            root.seed();
        else
            root.baselineSet = false;
    }

    // Sessions can briefly tear down and recreate their stream when the
    // selected source changes; waiting for the state to stay put for a
    // moment keeps those blips from flashing the stack
    onActiveChanged: announce.restart()

    Timer {
        id: announce

        interval: 300
        onTriggered: root.sync()
    }
}
