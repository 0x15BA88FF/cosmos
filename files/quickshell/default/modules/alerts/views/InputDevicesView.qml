import QtQuick
import QtQuick.Layouts
import Quickshell.Io

import "../../../config"
import "../../../services"
import "../../common"

// The input-device alerts: pills that pop when an input device connects
// ("Input Connected · USB Microphone") or disconnects. Mirror of the
// output-device alerts: one view owning both, since the trigger is
// shared — an id-diff of AudioDevicesService.inputs between one node-set
// change and the next. The startup population is the baseline, never a
// set of events
Item {
    id: root

    // id -> human name of each current input device
    readonly property var snapshot: {
        const map = {};
        for (const node of AudioDevicesService.inputs)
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
            AlertService.beginClose("input-disconnected");
            AlertService.push("input-connected");
        }

        for (const id in root.previous) {
            if (id in root.snapshot)
                continue;
            root.disconnectedName = root.previous[id];
            // a disconnection falsifies a showing connected alert
            AlertService.beginClose("input-connected");
            AlertService.push("input-disconnected");
        }

        root.previous = root.snapshot;
    }

    // Stand-in name for test pushes: the current default input
    function fallbackName() {
        const node = VolumeService.source;
        return node ? (node.description || node.name || "") : "";
    }

    // The connected card content: a one-liner that fills the shared alert width
    Component {
        id: connectedCard

        RowLayout {
            spacing: 8

            Icon {
                name: "mic"
                size: 16
                color: Config.greenColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Input Connected"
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
                name: "mic-off"
                size: 16
                color: Config.dangerColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Input Disconnected"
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
        AlertService.register("input-connected", connectedCard, AlertService.low);
        AlertService.register("input-disconnected", disconnectedCard, AlertService.low);
    }

    // Namespaced under alert- so per-alert targets never collide with
    // other modules or other alerts' subjects
    IpcHandler {
        target: "alert-input-connected"

        // quickshell ipc call alert-input-connected display "USB Microphone";
        // without a name the current default input is shown
        function display(name: string): void {
            root.connectedName = name || root.fallbackName();
            AlertService.push("input-connected");
        }
    }

    IpcHandler {
        target: "alert-input-disconnected"

        // quickshell ipc call alert-input-disconnected display "USB Microphone"
        function display(name: string): void {
            root.disconnectedName = name || root.fallbackName();
            AlertService.push("input-disconnected");
        }
    }
}
