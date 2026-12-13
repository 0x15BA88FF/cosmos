import QtQuick
import QtQuick.Layouts

import "../../config"

Item {
    id: root

    property int size: 40
    property bool shown: true
    property bool revealActive: false
    property string title: ""
    property var rows: []
    property real value: 0
    property color accent: Config.foreground
    property string iconName: "cpu"
    property string valueText: ""
    property string unitText: "%"
    property bool glow: false
    // Published so the status view can aggregate it and the scene probe can
    // read it (a HoverHandler is not an Item, so it never shows up in a
    // scene walk — the host has to expose its own hover state)
    readonly property bool tooltipOpen: tip.hovered

    function reveal() {
        if (gauge)
            gauge.reveal();
    }

    onRevealActiveChanged: if (revealActive) reveal()
    Component.onCompleted: if (revealActive) reveal()

    readonly property int pad: Math.round(size * 0.15)

    // The implicit size is the layout input and does not animate: it is the
    // meter's settled target, which is what a parent should lay out from.
    implicitWidth: shown ? gauge.implicitWidth + 2 * pad : 0
    implicitHeight: shown ? gauge.implicitHeight + 2 * pad : 0

    // The explicit size eases toward it, so a meter appearing or going away
    // (a disk being unmounted, a battery showing up) grows and shrinks rather
    // than popping. The enclosing Row positions children by `width` and
    // reports its own implicitWidth from the laid-out extent, so animating
    // here is what carries the motion all the way up to the panel.
    //
    // The Behaviors used to sit on `implicitWidth`/`implicitHeight` instead —
    // animating the very value parents lay out from (DI-020). The comment
    // there recorded the bug that drove it: at one point `width` and
    // `implicitWidth` were two independent animated expressions that could
    // disagree, letting the rightmost meters drift outside the panel. One
    // source of truth fixes that without animating a layout input. They were
    // also SmoothedAnimations with `duration` and `easing.type` set, neither
    // of which that type honours — it is driven by `velocity` — so the stated
    // 350ms was never what ran.
    width: implicitWidth
    height: implicitHeight

    Behavior on width {
        NumberAnimation {
            duration: Config.durationStandard
            easing.type: Config.easingStandard
        }
    }

    Behavior on height {
        NumberAnimation {
            duration: Config.durationStandard
            easing.type: Config.easingStandard
        }
    }
    opacity: shown ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Config.durationStandard; easing.type: Config.easingStandard } }
    visible: opacity > 0.01
    z: 0

    Gauge {
        id: gauge

        x: root.pad
        y: root.pad
        size: root.size
        value: root.value
        accent: root.accent
        iconName: root.iconName
        valueText: root.valueText
        unitText: root.unitText
        glow: root.glow
    }

    // The meter's tooltip. This used to be a Rectangle declared right here,
    // positioned below the gauge — which put it inside the island's pill and
    // forced the pill to stop clipping for the whole time the status view was
    // up, so that it could be seen (DI-001/DI-013). It now goes through the
    // shared Tooltip, which renders in the island's OverlayLayer above the
    // panel, so the panel can clip unconditionally.
    //
    // No show delay, as before: the meters are a dense readout and the bubble
    // appearing immediately is the intended feel. The grace period on hiding
    // lives in Tooltip now and applies everywhere.
    Tooltip {
        id: tip

        active: root.shown
        showDelay: 0
        margin: 14
        content: gaugeTooltip
    }

    Component {
        id: gaugeTooltip

        TooltipRows {
            title: root.title
            accent: root.accent
            rows: root.rows
        }
    }
}
