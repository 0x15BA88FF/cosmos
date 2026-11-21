import QtQuick
import QtQuick.Layouts
import Quickshell.Io

import "../../../config"
import "../../../services"
import "../../common"

// The microphone-activity alerts: the pills that pop when the first app
// starts capturing the microphone ("Microphone on · Discord") and when the
// last one releases it. The trigger is the live set of pipewire capture
// streams, so it follows the same graph the system's privacy indicator
// does — apps, browsers and command-line recorders alike. A capture that is
// already running when the shell starts is the baseline, never an event
Item {
    id: root

    readonly property var nodes: CaptureService.microphones
    readonly property bool active: root.nodes.length > 0

    // App names read live while capturing; once the last stream goes the
    // list empties, so the stop card keeps the last names it saw
    readonly property string names: CaptureService.describe(root.nodes)

    property string lastNames: ""

    onNamesChanged: if (root.names)
        root.lastNames = root.names

    function activeDetail() {
        return root.names || "capture active";
    }

    function inactiveDetail() {
        return root.lastNames || "capture stopped";
    }

    // The microphone-on alert's card content: a one-liner that fills the shared alert width
    Component {
        id: activeCard

        RowLayout {
            spacing: 8

            Icon {
                name: "mic"
                size: 16
                color: Config.purpleColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Microphone on"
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
                name: "mic-off"
                size: 16
                color: Config.greenColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Microphone off"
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
        AlertService.register("mic-active", activeCard, AlertService.normal);
        AlertService.register("mic-inactive", inactiveCard, AlertService.low);

        if (CaptureService.ready)
            root.seed();
    }

    // Namespaced under alert- so per-alert targets never collide with
    // other modules or other alerts' subjects
    IpcHandler {
        target: "alert-mic-active"

        // quickshell ipc call alert-mic-active display
        function display(): void {
            AlertService.push("mic-active");
        }
    }

    IpcHandler {
        target: "alert-mic-inactive"

        // quickshell ipc call alert-mic-inactive display
        function display(): void {
            AlertService.push("mic-inactive");
        }
    }

    // The capture running when the shell starts is a state, not an event.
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
            AlertService.beginClose("mic-inactive");
            AlertService.push("mic-active");
        } else {
            AlertService.beginClose("mic-active");
            AlertService.push("mic-inactive");
        }
    }

    onReadyChanged: {
        if (CaptureService.ready)
            root.seed();
        else
            root.baselineSet = false;
    }

    // Apps sometimes open and close a stream in the same breath (device
    // probing, a permission check); waiting for the state to stay put for
    // a moment keeps those blips from flashing the stack
    onActiveChanged: announce.restart()

    Timer {
        id: announce

        interval: 300
        onTriggered: root.sync()
    }
}
