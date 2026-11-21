import QtQuick

import "../../../config"
import "../../../services"
import "../../common"

Item {
    id: root
    implicitWidth: 24
    implicitHeight: 24

    readonly property color cpuColor: "#5eb1ff"
    readonly property color memColor: "#b78cff"
    readonly property color alertColor: "#ff6b6b"

    readonly property bool charging: BatteryService.charging
    readonly property bool hasBattery: BatteryService.present

    property real cpuShown: SystemService.cpu
    property real memShown: SystemService.mem
    property real batShown: BatteryService.level

    Behavior on cpuShown { NumberAnimation { duration: 600; easing.type: Easing.OutCubic } }
    Behavior on memShown { NumberAnimation { duration: 600; easing.type: Easing.OutCubic } }
    Behavior on batShown { NumberAnimation { duration: 600; easing.type: Easing.OutCubic } }

    onCpuShownChanged: canvas.requestPaint()
    onMemShownChanged: canvas.requestPaint()
    onBatShownChanged: canvas.requestPaint()
    onChargingChanged: canvas.requestPaint()
    onHasBatteryChanged: canvas.requestPaint()

    readonly property color batColor: {
        if (batShown <= 0.15 && !charging) return alertColor;
        if (batShown <= 0.30 && !charging) return "#ffb454";
        return "#7be0a4";
    }

    function tone(base, v) {
        const t = Math.max(0, Math.min(1, (v - 0.8) / 0.15));
        return Qt.tint(base, Qt.rgba(root.alertColor.r, root.alertColor.g, root.alertColor.b, t));
    }

    Canvas {
        id: canvas
        anchors.fill: parent

        readonly property real cx: 12
        readonly property real cy: 12
        readonly property real startAngle: -Math.PI / 2

        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            ctx.lineCap = "round";

            function ring(radius, width, value, color) {
                const sweep = Math.PI * 2 * Math.max(value, 0.03);
                ctx.strokeStyle = color;
                ctx.lineWidth = width;

                ctx.globalAlpha = 0.2;
                ctx.beginPath();
                ctx.arc(canvas.cx, canvas.cy, radius, 0, Math.PI * 2);
                ctx.stroke();

                ctx.globalAlpha = 1;
                ctx.beginPath();
                ctx.arc(canvas.cx, canvas.cy, radius, canvas.startAngle, canvas.startAngle + sweep);
                ctx.stroke();
            }

            function pie(radius, value, color) {
                const sweep = Math.PI * 2 * Math.max(value, 0.03);
                ctx.fillStyle = color;

                ctx.globalAlpha = 0.2;
                ctx.beginPath();
                ctx.arc(canvas.cx, canvas.cy, radius, 0, Math.PI * 2);
                ctx.fill();

                ctx.globalAlpha = 1;
                ctx.beginPath();
                ctx.moveTo(canvas.cx, canvas.cy);
                ctx.arc(canvas.cx, canvas.cy, radius, canvas.startAngle, canvas.startAngle + sweep);
                ctx.closePath();
                ctx.fill();
            }

            ring(10.6, 2.1, root.cpuShown, root.tone(root.cpuColor, root.cpuShown));
            ring(7.4, 2.1, root.memShown, root.tone(root.memColor, root.memShown));

            if (root.hasBattery) {
                if (root.charging)
                    pie(5.2, root.batShown, root.batColor);
                else
                    ring(4.2, 2.1, root.batShown, root.batColor);
            }
        }
    }

    Tooltip {
        text: root.hasBattery
            ? "CPU %1% · Memory %2% · Battery %3%"
                .arg(Math.round(root.cpuShown * 100))
                .arg(Math.round(root.memShown * 100))
                .arg(Math.round(root.batShown * 100))
            : "CPU %1% · Memory %2%"
                .arg(Math.round(root.cpuShown * 100))
                .arg(Math.round(root.memShown * 100))
    }
}
