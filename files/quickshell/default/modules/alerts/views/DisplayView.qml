import QtQuick
import QtQuick.Layouts
import Quickshell.Io

import "../../../config"
import "../../../services"
import "../../common"

// The display alerts: pills for a monitor appearing or disappearing and
// for a resolution / layout change. DisplayService polls hyprctl and this
// view diffs the monitor names plus a signature of every monitor's geometry.
// The first snapshot is the baseline, never a set of events
Item {
    id: root

    readonly property var snapshot: DisplayService.snapshot

    property var previous: null
    property string previousLayout: ""

    property string connectedDetail: ""
    property string disconnectedName: ""
    property string layoutDetail: ""

    function layoutText() {
        const list = root.snapshot;
        if (!list || list.length === 0)
            return "layout changed";

        const count = list.length === 1 ? "1 display" : list.length + " displays";
        return count + " · " + DisplayService.describe(list[0]);
    }

    function reconcile() {
        const now = root.snapshot;

        // Compute the signature from the snapshot we are diffing, not from
        // a separate binding that may still hold the previous poll's value
        const key = DisplayService.signature(now);

        if (root.previous === null) {
            root.previous = now;
            root.previousLayout = key;
            return;
        }

        const before = root.previous;
        const beforeNames = before.map(m => m.name);
        const nowNames = now.map(m => m.name);

        const added = now.filter(m => beforeNames.indexOf(m.name) === -1);
        const removed = before.filter(m => nowNames.indexOf(m.name) === -1);

        if (added.length > 0) {
            root.connectedDetail = DisplayService.describe(added[0]);
            AlertService.push("display-connected");
        }

        if (removed.length > 0) {
            root.disconnectedName = removed[0].name || "display";
            AlertService.push("display-disconnected");
        }

        // Same monitors but a different geometry or arrangement
        if (added.length === 0 && removed.length === 0 && key !== root.previousLayout) {
            root.layoutDetail = root.layoutText();
            AlertService.push("display-layout-changed");
        }

        root.previous = now;
        root.previousLayout = key;
    }

    onSnapshotChanged: root.reconcile()

    // A monitor was plugged in
    Component {
        id: connectedCard

        RowLayout {
            spacing: 8

            Icon {
                name: "monitor"
                size: 16
                color: Config.greenColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Display Connected"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: root.connectedDetail || "new display"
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
                name: "monitor-off"
                size: 16
                color: Config.dangerColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Display Disconnected"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: root.disconnectedName || "display"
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
        id: layoutCard

        RowLayout {
            spacing: 8

            Icon {
                name: "monitor-up"
                size: 16
                color: Config.amberColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Display Layout Changed"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: root.layoutDetail || "resolution or arrangement changed"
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
        AlertService.register("display-connected", connectedCard, AlertService.normal);
        AlertService.register("display-disconnected", disconnectedCard, AlertService.normal);
        AlertService.register("display-layout-changed", layoutCard, AlertService.low);
    }

    IpcHandler {
        target: "alert-display-connected"

        // quickshell ipc call alert-display-connected display "DP-1"
        function display(name: string): void {
            root.connectedDetail = name || "new display";
            AlertService.push("display-connected");
        }
    }

    IpcHandler {
        target: "alert-display-disconnected"

        // quickshell ipc call alert-display-disconnected display "DP-1"
        function display(name: string): void {
            root.disconnectedName = name || "display";
            AlertService.push("display-disconnected");
        }
    }

    IpcHandler {
        target: "alert-display-layout-changed"

        // quickshell ipc call alert-display-layout-changed display "2 displays"
        function display(detail: string): void {
            root.layoutDetail = detail || "resolution or arrangement changed";
            AlertService.push("display-layout-changed");
        }
    }
}
