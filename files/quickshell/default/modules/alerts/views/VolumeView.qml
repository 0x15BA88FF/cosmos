import QtQuick
import QtQuick.Layouts
import Quickshell.Io

import "../../../config"
import "../../../services"
import "../../common"

// The volume OSD: the pill that pops on volume or mute changes and rides
// the alert stack like the other cards. Watches the default audio sink
// directly, so every volume change on the system pops it — keybinds, an
// app adjusting its own output, wpctl in a script — not just the IPC call
// the volume keybinds make
Item {
    id: root

    readonly property bool ready: VolumeService.sinkReady
    readonly property real level: VolumeService.sinkVolume
    readonly property bool muted: VolumeService.sinkMuted

    // Mute doesn't change the volume: the bar drains to empty and the
    // crossed-out speaker explains why while the number keeps its value
    readonly property real displayLevel: root.muted ? 0 : root.level

    // The bar has no room for overdrive: maxLevel (150%) is a full bar, so
    // the fill is the level's share of the ceiling, never past it
    readonly property real fill: Math.min(1, root.displayLevel / VolumeService.maxLevel)

    // Past 100% (and not muted) the icon and bar go red: overdrive is
    // worth noticing
    readonly property bool overdrive: !root.muted && root.level > 1

    readonly property color accent: root.overdrive ? Config.dangerColor : Config.purpleColor

    function icon() {
        if (root.muted)
            return "volume-x";
        return root.level < 0.5 ? "volume-1" : "volume-2";
    }

    // The OSD's card content: the shared level card, fed the sink's state
    Component {
        id: volumeCard

        LevelCard {
            iconName: root.icon()
            accent: root.accent
            fill: root.fill
            percent: root.level * 100
        }
    }

    Component.onCompleted: {
        AlertService.register("volume", volumeCard, AlertService.low);

        // The pipewire sync may already be done by the time this view is
        // created (always the case on a config reload): ready never flips,
        // so arming cannot wait for its change handler alone
        if (root.ready)
            settle.restart();
    }

    // OSD IPC, shared with the other OSDs: the keybinds call
    //
    //   quickshell ipc call osd volume
    //   quickshell ipc call osd mic
    //   quickshell ipc call osd backlight
    //
    // after changing the sink / source / backlight. The target is defined
    // once here; the mic and backlight OSDs' functions join it
    IpcHandler {
        target: "osd"

        function volume(): void {
            AlertService.push("volume");
        }

        function mic(): void {
            AlertService.push("mic");
        }

        function backlight(): void {
            AlertService.push("backlight");
        }
    }

    // A burst of key repeats or a slider drag produces a change every few
    // milliseconds; pushing per change would churn the stack model for
    // nothing, so they coalesce into one push per 100ms breath — pushing
    // an already-showing card just revives it and refreshes its lifespan
    Timer {
        id: announce

        interval: 100
        onTriggered: AlertService.push("volume")
    }

    // Armed only once the sink has settled: the first volume sync after
    // shell start or a default-sink switch is a state, not an event, and
    // must not pop the OSD. A sink switch flickers the sink (and ready)
    // through null, so the guard re-arms across those
    property bool settled: false

    Timer {
        id: settle

        interval: 300
        onTriggered: {
            root.settled = true;

            // A sink switch pending across the settle: the new device's
            // volume is only meaningful once the tracker has bound it
            if (root.pendingAnnounce) {
                root.pendingAnnounce = false;
                announce.restart();
            }
        }
    }

    onReadyChanged: {
        root.settled = false;
        if (root.ready)
            settle.restart();
    }

    // Switching output devices (headphones in, bluetooth connect, ...)
    // announces the OSD after the new sink has settled — a switch is an
    // event worth showing, unlike the initial sync at startup
    readonly property var sink: VolumeService.sink

    property bool pendingAnnounce: false

    onSinkChanged: {
        if (!root.settled)
            return; // ride the settle that the ready flicker already armed

        root.settled = false;
        root.pendingAnnounce = true;
        settle.restart();
    }

    onLevelChanged: if (root.settled)
        announce.restart()

    onMutedChanged: if (root.settled)
        announce.restart()
}
