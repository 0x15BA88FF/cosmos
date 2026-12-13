import QtQuick
import QtQuick.Effects
import QtQuick.Shapes

import "../../config"

Item {
    id: root

    property int size: 40
    property real value: 0
    property color accent: Config.cpuColor
    property string iconName: "cpu"
    property string valueText: ""
    property string unitText: "%"
    property bool glow: false

    readonly property real u: size / 44
    implicitWidth: Math.round(37.4 * u)
    implicitHeight: implicitWidth
    readonly property real cx: implicitWidth / 2
    readonly property real cy: implicitHeight / 2
    readonly property int radius: Math.round(17 * u)
    readonly property int stroke: Math.max(1, Math.round(3.4 * u))

    property real shown: 0
    readonly property real targetShown: Math.max(0, Math.min(100, value))

    // Eases the meter toward its current value. Opening the status view
    // replays the sweep from empty instead of snapping to the current value.
    NumberAnimation {
        id: shownAnim
        target: root
        property: "shown"
        duration: Config.durationReveal
        easing.type: Config.easingStandard
    }

    function tweenTo(value) {
        shownAnim.stop();
        shownAnim.from = root.shown;
        shownAnim.to = value;
        shownAnim.start();
    }

    function reveal() {
        shownAnim.stop();
        root.shown = 0;
        tweenTo(root.targetShown);
    }

    onTargetShownChanged: tweenTo(root.targetShown)

    Component.onCompleted: {
        shownAnim.stop();
        root.shown = root.targetShown;
    }
    Behavior on accent {
        ColorAnimation { duration: Config.durationStandard; easing.type: Config.easingStandard }
    }

    property real glowAmount: 0
    SequentialAnimation on glowAmount {
        running: root.glow
        loops: Animation.Infinite
        NumberAnimation { to: 1; duration: Config.durationPulse; easing.type: Config.easingPulse }
        NumberAnimation { to: 0; duration: Config.durationPulse; easing.type: Config.easingPulse }
    }
    onGlowChanged: {
        if (!glow)
            glowAmount = 0;
    }

    Item {
        anchors.fill: parent
        layer.enabled: root.glowAmount > 0
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: root.accent
            shadowBlur: 1
            shadowOpacity: root.glowAmount
        }

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                fillColor: "transparent"
                strokeColor: Qt.rgba(1, 1, 1, 0.14)
                strokeWidth: root.stroke
                capStyle: ShapePath.RoundCap
                PathAngleArc {
                    centerX: root.cx
                    centerY: root.cy
                    radiusX: root.radius
                    radiusY: root.radius
                    startAngle: 150
                    sweepAngle: 240
                }
            }

            ShapePath {
                fillColor: "transparent"
                strokeColor: root.shown > 0.5 ? root.accent : "transparent"
                strokeWidth: root.stroke
                capStyle: ShapePath.RoundCap
                PathAngleArc {
                    centerX: root.cx
                    centerY: root.cy
                    radiusX: root.radius
                    radiusY: root.radius
                    startAngle: 150
                    sweepAngle: 240 * root.shown / 100
                }
            }
        }

        Icon {
            name: root.iconName
            size: Math.round(root.size * 0.36)
            // The glyph inside the ring. `white` here was the contrast bug
            // in the status view: fine on a near-black pill, invisible on a
            // light one, and unreachable by any theme either way.
            color: Config.foreground
            x: Math.round(root.cx - width / 2)
            y: Math.round(root.implicitHeight * 0.475 - height / 2)
        }

        GaugeLabel {
            x: Math.round(root.cx - width / 2)
            y: root.height - height
            value: root.valueText
            unit: root.unitText
            color: Config.foreground
            valueSize: Math.round(11.5 * root.u)
        }
    }
}
