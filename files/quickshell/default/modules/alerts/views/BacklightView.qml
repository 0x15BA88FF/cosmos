import QtQuick
import QtQuick.Layouts
import Quickshell.Io

import "../../../config"
import "../../../services"
import "../../common"

// The backlight OSD: the pill that pops on brightness changes and rides
// the alert stack like the other cards. Watches the backlight device
// directly, so every brightness change on the system pops it — keybinds,
// brightnessctl in a script, an app dimming the screen — not just the IPC
// call the brightness keybinds make
Item {
    id: root

    readonly property bool ready: BacklightService.ready
    readonly property real level: BacklightService.level

    // The bar is a straight share of the device's ceiling: unlike volume
    // there is no overdrive past 100%, so the fill is the level itself
    readonly property real fill: root.level

    readonly property color accent: Config.amberColor

    // The sun gains rays as the screen brightens, so the icon reads the
    // level at a glance like the volume speaker does
    function icon() {
        if (root.level < 1 / 3)
            return "sun-dim";
        if (root.level < 2 / 3)
            return "sun-medium";
        return "sun";
    }

    // The OSD's card content: the shared level card, fed the device state
    Component {
        id: backlightCard

        LevelCard {
            iconName: root.icon()
            accent: root.accent
            fill: root.fill
            percent: root.level * 100
        }
    }

    Component.onCompleted: {
        AlertService.register("backlight", backlightCard, AlertService.low);

        // A config reload can find the device already read: ready never
        // flips then, so arming cannot wait for its change handler alone
        if (root.ready)
            settle.restart();
    }

    // A burst of key repeats or a script stepping brightness produces a
    // change every few hundred milliseconds; pushing per change would
    // churn the stack model for nothing, so they coalesce into one push
    // per 100ms breath — pushing an already-showing card just revives it
    // and refreshes its lifespan
    Timer {
        id: announce

        interval: 100
        onTriggered: AlertService.push("backlight")
    }

    // Armed only once the device has settled: the first brightness read
    // after shell start is a state, not an event, and must not pop the OSD
    property bool settled: false

    Timer {
        id: settle

        interval: 300
        onTriggered: root.settled = true
    }

    onReadyChanged: {
        root.settled = false;
        if (root.ready)
            settle.restart();
    }

    onLevelChanged: if (root.settled)
        announce.restart()
}
