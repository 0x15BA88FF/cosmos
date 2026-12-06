import QtQuick

import "../../config"

// A ring that fills clockwise from the top: the pomodoro's phase, the timer's
// countdown, the stopwatch's wrapping second hand, and the small one the
// collapsed island shows beside its clock.
//
// A Canvas rather than two rotated rectangles or a Shape, for the same reason
// HoldToConfirmButton's confirmation ring is one: an arc with a round cap is
// what this is, and `arc()` draws it in one call. It repaints when the
// progress changes and at no other time — once a second for a countdown, which
// is nothing, and never while the panel is closed because the value has
// stopped changing.
Item {
    id: root

    // 0..1, clamped. Values outside that are a caller bug rather than a
    // wrapping intention — the stopwatch does its own wrapping and hands over
    // a fraction.
    property real progress: 0

    property real thickness: Config.clockRingThickness

    property color color: Config.foregroundColor

    // The groove the arc runs in. Dim rather than absent, so a ring at zero is
    // still visibly a ring and the control does not appear to be missing.
    property color trackColor: Qt.alpha(Config.foregroundColor, 0.12)

    readonly property real clamped: Math.max(0, Math.min(1, root.progress))

    implicitWidth: Config.clockRingSize
    implicitHeight: Config.clockRingSize

    Canvas {
        id: canvas

        anchors.fill: parent

        onPaint: {
            const ctx = canvas.getContext("2d");
            ctx.reset();

            const radius = Math.min(canvas.width, canvas.height) / 2 - root.thickness / 2;
            const cx = canvas.width / 2;
            const cy = canvas.height / 2;

            ctx.lineWidth = root.thickness;
            ctx.lineCap = "round";

            ctx.strokeStyle = root.trackColor.toString();
            ctx.beginPath();
            ctx.arc(cx, cy, radius, 0, Math.PI * 2);
            ctx.stroke();

            if (root.clamped <= 0)
                return;

            // From twelve o'clock, which is where a clock face starts and
            // where every ring in this shell starts
            ctx.strokeStyle = root.color.toString();
            ctx.beginPath();
            ctx.arc(cx, cy, radius, -Math.PI / 2,
                    -Math.PI / 2 + Math.PI * 2 * root.clamped);
            ctx.stroke();
        }
    }

    onClampedChanged: canvas.requestPaint()
    onColorChanged: canvas.requestPaint()
    onTrackColorChanged: canvas.requestPaint()
    onThicknessChanged: canvas.requestPaint()
}
