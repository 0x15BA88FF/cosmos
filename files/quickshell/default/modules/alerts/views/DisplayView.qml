import QtQuick
import QtQuick.Layouts
import Quickshell.Io

import "../../../config"
import "../../../services"
import "../../common"

// The display alerts: one pill that pops when a monitor appears or
// disappears and, separately, when the resolution / layout changes. The
// appearing / disappearing half is one alert for the whole phenomenon — the
// card picks its look from whether any display is connected — because an
// appearance and a disappearance are mutually exclusive. The layout change
// is its own event. DisplayService polls hyprctl and this view diffs the
// monitor names plus a signature of every monitor's geometry. The first
// snapshot is the baseline, never a set of events
Item {
    id: root

    readonly property var snapshot: DisplayService.snapshot

    property var previous: null
    property string previousLayout: ""

    property string connectedDetail: ""
    property string disconnectedName: ""
    property string layoutDetail: ""

    // The alert's current look: whether any display is connected, unless
    // overridden
    readonly property bool connected: {
        if (root.stateOverride !== "")
            return root.stateOverride === "connected";
        const list = root.snapshot;
        return !!(list && list.length > 0);
    }

    // Empty means "follow the live state"; a value forces the alert's look
    property string stateOverride: ""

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
            AlertService.push("display");
        }

        if (removed.length > 0) {
            root.disconnectedName = removed[0].name || "display";
            AlertService.push("display");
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

    // The display card content: connected or disconnected look, picked by
    // the connection state
    Component {
        id: displayCard

        RowLayout {
            spacing: 8

            Icon {
                name: root.connected ? "monitor" : "monitor-off"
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
                text: root.connected ? root.connectedDetail : root.disconnectedName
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

    // The layout-change card content: the same monitors, different geometry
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
                text: "Layout"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                wrapMode: Text.NoWrap
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: root.layoutDetail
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
        AlertService.register("display", displayCard, AlertService.normal);
        AlertService.register("display-layout-changed", layoutCard, AlertService.low);
    }

    IpcHandler {
        target: "alert-display"

        // quickshell ipc call alert-display display "DP-1" "connected";
        // without a name the current default display is shown
        function display(name: string, state: string): void {
            if (state === "disconnected")
                root.disconnectedName = name || "display";
            else
                root.connectedDetail = name || "display";
            root.stateOverride = state || "";
            AlertService.push("display");
        }
    }

    IpcHandler {
        target: "alert-display-layout-changed"

        // quickshell ipc call alert-display-layout-changed display "2 displays"
        function display(detail: string): void {
            root.layoutDetail = detail || "layout changed";
            AlertService.push("display-layout-changed");
        }
    }
}
