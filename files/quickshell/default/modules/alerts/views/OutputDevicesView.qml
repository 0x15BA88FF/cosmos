import QtQuick
import QtQuick.Layouts
import Quickshell.Io

import "../../../config"
import "../../../services"
import "../../common"

// The output-device alerts: pills that pop when an output device connects
// ("Output Connected · USB Headphones") or disconnects. One view owning
// both, since the trigger is shared: an id-diff of
// AudioDevicesService.outputs between one node-set change and the next.
// The startup population is the baseline, never a set of events
Item {
    id: root

    // id -> human name of each current output device
    readonly property var snapshot: {
        const map = {};
        for (const node of AudioDevicesService.outputs)
            map[node.id] = node.description || node.name;
        return map;
    }

    // The previous snapshot; null until the first one lands, so devices
    // present at startup never count as connections
    property var previous: null

    // Names of the most recent connected / disconnected devices, read by
    // the cards; a revived card shows the latest event's device
    property string connectedName: ""
    property string disconnectedName: ""

    onSnapshotChanged: {
        if (root.previous === null) {
            root.previous = root.snapshot;
            return;
        }

        for (const id in root.snapshot) {
            if (id in root.previous)
                continue;
            root.connectedName = root.snapshot[id];
            // a reconnection falsifies a showing disconnected alert
            AlertService.beginClose("output-disconnected");
            AlertService.push("output-connected");
        }

        for (const id in root.previous) {
            if (id in root.snapshot)
                continue;
            root.disconnectedName = root.previous[id];
            // a disconnection falsifies a showing connected alert
            AlertService.beginClose("output-connected");
            AlertService.push("output-disconnected");
        }

        root.previous = root.snapshot;
    }

    // Stand-in name for test pushes: the current default output
    function fallbackName() {
        const node = VolumeService.sink;
        return node ? (node.description || node.name || "") : "";
    }

    // The connected card content: a one-liner that fills the shared alert width
    Component {
        id: connectedCard

        RowLayout {
            spacing: 8

            Icon {
                name: "headphones"
                size: 16
                color: Config.greenColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Output Connected"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: root.connectedName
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
                text: "Output Disconnected"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: root.disconnectedName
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
        AlertService.register("output-connected", connectedCard, AlertService.low);
        AlertService.register("output-disconnected", disconnectedCard, AlertService.low);
    }

    // Namespaced under alert- so per-alert targets never collide with
    // other modules or other alerts' subjects
    IpcHandler {
        target: "alert-output-connected"

        // quickshell ipc call alert-output-connected display "USB Headphones";
        // without a name the current default output is shown
        function display(name: string): void {
            root.connectedName = name || root.fallbackName();
            AlertService.push("output-connected");
        }
    }

    IpcHandler {
        target: "alert-output-disconnected"

        // quickshell ipc call alert-output-disconnected display "USB Headphones"
        function display(name: string): void {
            root.disconnectedName = name || root.fallbackName();
            AlertService.push("output-disconnected");
        }
    }
}
