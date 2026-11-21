import QtQuick

import "../../config"

// Circular button that confirms through a press-and-hold: a ring fills
// around the icon while it is held, releasing early cancels and drains the
// ring back, and only a completed hold fires the action
Item {
    id: root

    property string icon: ""

    property int iconSize: 16

    // How long the hold takes to fill the ring
    property int holdDuration: 900

    // Ring and icon tint while the hold is arming
    property color armColor: Config.dangerColor

    // Fired once when the hold completes; a quick release fires nothing
    signal held()

    // Emitted when the hold begins, so the caller can treat the press as
    // island input and keep the island open for the hold's duration
    signal pressStarted()

    implicitWidth: 24
    implicitHeight: 24

    // Ring progress, filled by the hold timer and drained by the release
    // timer; driven by timers rather than an animated binding so every hold
    // fills at the same pace no matter how the previous one ended
    property real progress: 0

    readonly property bool holding: area.pressed
    onHoldingChanged: {
        if (holding) {
            drain.stop();
            fill.restart();
        } else {
            fill.stop();
            drain.restart();
        }
    }

    // Guards against repeat firing while the hold continues past completion;
    // re-arms on release
    property bool fired: false

    onProgressChanged: {
        ring.requestPaint();

        if (root.progress >= 1 && !root.fired) {
            root.fired = true;
            root.held();
        }
    }

    // Press feedback shrinks the button slightly instead of tinting the bg
    scale: area.pressed ? 0.88 : 1
    Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: Qt.alpha(Config.foregroundColor, 0.15)
    }

    // Confirmation ring, redrawn on every progress tick
    Canvas {
        id: ring

        anchors.fill: parent
        visible: root.progress > 0

        onPaint: {
            const ctx = ring.getContext("2d");
            ctx.reset();
            ctx.lineWidth = 2;
            ctx.lineCap = "round";
            ctx.strokeStyle = root.armColor.toString();
            ctx.beginPath();
            ctx.arc(ring.width / 2, ring.height / 2, ring.width / 2 - 1,
                    -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * root.progress);
            ctx.stroke();
        }

        onWidthChanged: requestPaint()
    }

    Icon {
        name: root.icon
        size: root.iconSize
        anchors.centerIn: parent
        color: root.holding ? root.armColor : Config.foregroundColor
        Behavior on color { ColorAnimation { duration: 150 } }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onPressed: root.pressStarted()
        onReleased: root.fired = false
        onCanceled: root.fired = false
    }

    // Fills the ring over holdDuration
    Timer {
        id: fill

        interval: 16
        repeat: true
        triggeredOnStart: true

        onTriggered: {
            root.progress = Math.min(1, root.progress + interval / root.holdDuration);
            if (root.progress >= 1)
                fill.stop();
        }
    }

    // Drains the ring quickly on release or cancel
    Timer {
        id: drain

        interval: 16
        repeat: true

        onTriggered: {
            root.progress = Math.max(0, root.progress - interval / 180);
            if (root.progress <= 0)
                drain.stop();
        }
    }
}
