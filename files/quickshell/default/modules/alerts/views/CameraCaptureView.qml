import QtQuick
import QtQuick.Layouts
import Quickshell.Io

import "../../../config"
import "../../../services"
import "../../common"

// The camera-activity alerts: the pills that pop when the first app starts
// capturing a camera ("Camera on · Firefox") and when the last one releases
// it. The trigger is the live set of pipewire video capture streams, so it
// follows the same graph the system's privacy indicator does. A capture
// that is already running when the shell starts is the baseline, never an
// event
Item {
    id: root

    readonly property var nodes: CaptureService.cameras
    readonly property bool active: root.nodes.length > 0

    // App names read live while capturing; once the last stream goes the
    // list empties, so the stop card keeps the last names it saw
    readonly property string names: CaptureService.describe(root.nodes)

    property string lastNames: ""

    onNamesChanged: if (root.names)
        root.lastNames = root.names

    function activeDetail() {
        return root.names || "video capture active";
    }

    function inactiveDetail() {
        return root.lastNames || "video capture stopped";
    }

    // The camera-on alert's card content: a one-liner that fills the shared alert width
    Component {
        id: activeCard

        RowLayout {
            spacing: 8

            Icon {
                name: "camera"
                size: 16
                color: Config.amberColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Camera on"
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
                name: "camera-off"
                size: 16
                color: Config.greenColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Camera off"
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
        AlertService.register("camera-active", activeCard, AlertService.normal);
        AlertService.register("camera-inactive", inactiveCard, AlertService.low);

        if (CaptureService.ready)
            root.seed();
    }

    // Namespaced under alert- so per-alert targets never collide with
    // other modules or other alerts' subjects
    IpcHandler {
        target: "alert-camera-active"

        // quickshell ipc call alert-camera-active display
        function display(): void {
            AlertService.push("camera-active");
        }
    }

    IpcHandler {
        target: "alert-camera-inactive"

        // quickshell ipc call alert-camera-inactive display
        function display(): void {
            AlertService.push("camera-inactive");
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
            AlertService.beginClose("camera-inactive");
            AlertService.push("camera-active");
        } else {
            AlertService.beginClose("camera-active");
            AlertService.push("camera-inactive");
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
