import QtQuick
import QtQuick.Layouts

import "../../../config"
import "../../../services"
import "../../common"

// The mic OSD: the pill that pops on mic volume or mute changes and rides
// the alert stack like the other cards. Watches the default audio source
// directly, so every change pops it — keybinds, an app adjusting its own
// input, wpctl in a script — not just the IPC call the mic keybind makes
Item {
    id: root

    readonly property bool ready: VolumeService.sourceReady
    readonly property real level: VolumeService.sourceVolume
    readonly property bool muted: VolumeService.sourceMuted

    // Mute doesn't change the volume: the bar drains to empty and the
    // crossed-out mic explains why while the number keeps its value
    readonly property real displayLevel: root.muted ? 0 : root.level

    // The bar has no room for overdrive: maxLevel (150%) is a full bar, so
    // the fill is the level's share of the ceiling, never past it
    readonly property real fill: Math.min(1, root.displayLevel / VolumeService.maxLevel)

    // Past 100% (and not muted) the icon and bar go red: overdrive is
    // worth noticing
    readonly property bool overdrive: !root.muted && root.level > 1

    readonly property color accent: root.overdrive ? Config.dangerColor : Config.purpleColor

    function icon() {
        return root.muted ? "mic-off" : "mic";
    }

    // The OSD's card content: the shared level card, fed the source's state
    Component {
        id: micCard

        LevelCard {
            iconName: root.icon()
            accent: root.accent
            fill: root.fill
            percent: root.level * 100
        }
    }

    Component.onCompleted: {
        AlertService.register("mic", micCard, AlertService.low);

        // The pipewire sync may already be done by the time this view is
        // created (always the case on a config reload): ready never flips,
        // so arming cannot wait for its change handler alone
        if (root.ready)
            settle.restart();
    }

    // A burst of key repeats or a slider drag produces a change every few
    // milliseconds; pushing per change would churn the stack model for
    // nothing, so they coalesce into one push per 100ms breath — pushing
    // an already-showing card just revives it and refreshes its lifespan
    Timer {
        id: announce

        interval: 100
        onTriggered: AlertService.push("mic")
    }

    // Armed only once the source has settled: the first volume sync after
    // shell start or a default-source switch is a state, not an event, and
    // must not pop the OSD. A source switch flickers the source (and
    // ready) through null, so the guard re-arms across those
    property bool settled: false

    Timer {
        id: settle

        interval: 300
        onTriggered: {
            root.settled = true;

            // A source switch pending across the settle: the new device's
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

    // Switching input devices (bluetooth headset connect, webcam unplug,
    // ...) announces the OSD after the new source has settled — a switch
    // is an event worth showing, unlike the initial sync at startup
    readonly property var source: VolumeService.source

    property bool pendingAnnounce: false

    onSourceChanged: {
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
