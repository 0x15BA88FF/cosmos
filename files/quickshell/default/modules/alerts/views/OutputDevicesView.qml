import QtQuick
import QtQuick.Layouts
import Quickshell.Io

import "../../../config"
import "../../../services"
import "../../common"

// The output-device alerts: one pill that pops when an output device
// connects ("Output Connected · USB Headphones") or disconnects. One view
// owning both, since the trigger is shared: an id-diff of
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

    // The alert's current look: whether any output is connected, unless
    // overridden
    readonly property bool connected: {
        if (root.stateOverride !== "")
            return root.stateOverride === "connected";
        const map = root.snapshot;
        for (const id in map)
            return true;
        return false;
    }

    // Empty means "follow the live state"; a value forces the alert's look
    property string stateOverride: ""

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
            AlertService.beginClose("output");
            AlertService.push("output");
        }

        for (const id in root.previous) {
            if (id in root.snapshot)
                continue;
            root.disconnectedName = root.previous[id];
            // a disconnection falsifies a showing connected alert
            AlertService.beginClose("output");
            AlertService.push("output");
        }

        root.previous = root.snapshot;
    }

    // Stand-in name for test pushes: the current default output
    function fallbackName() {
        const node = VolumeService.sink;
        return node ? (node.description || node.name || "") : "";
    }

    // The output card content: one component, connected or disconnected
    // look, picked by the connection state
    Component {
        id: outputCard

        RowLayout {
            spacing: 8

            Icon {
                name: root.connected ? "headphones"
                    : "unplug"
                size: 16
                color: root.connected ? Config.greenColor : Config.dangerColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: root.connected ? "Connected" : "Disconnected"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                wrapMode: Text.NoWrap
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: root.connected ? root.connectedName : root.disconnectedName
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

    Component.onCompleted: {
        AlertService.register("output", outputCard, AlertService.low);
    }

    // Namespaced under alert- so per-alert targets never collide with
    // other modules or other alerts' subjects
    IpcHandler {
        target: "alert-output"

        // quickshell ipc call alert-output display "USB Headphones" "connected";
        // without a name the current default output is shown
        function display(name: string, state: string): void {
            if (state === "disconnected")
                root.disconnectedName = name || root.fallbackName();
            else
                root.connectedName = name || root.fallbackName();
            root.stateOverride = state || "";
            AlertService.push("output");
        }
    }
}
