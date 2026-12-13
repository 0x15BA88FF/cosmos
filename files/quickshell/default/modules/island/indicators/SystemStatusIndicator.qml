import QtQuick

import "../../../config"
import "../../../services"
import "../../common"

Item {
    id: root

    signal clicked()

    implicitWidth: 24
    implicitHeight: 24

    // The same accents the status view's gauges wear, so CPU is one colour
    // in this shell rather than two. It used to be blue here and orange
    // there, with both hardcoded.
    readonly property color cpuColor: Config.cpuColor
    readonly property color memColor: Config.ramColor
    readonly property color alertColor: Config.dangerColor

    readonly property bool charging: BatteryService.charging
    readonly property bool hasBattery: BatteryService.present

    property bool revealActive: false
    readonly property real cpuTarget: SystemService.cpu
    readonly property real memTarget: SystemService.mem
    readonly property real batTarget: BatteryService.level
    property real cpuShown: 0
    property real memShown: 0
    property real batShown: 0

    // The rings ease toward their live values. Opening the island replays
    // them from empty instead of snapping to the current readings.
    NumberAnimation {
        id: cpuAnim
        target: root
        property: "cpuShown"
        duration: Config.durationReveal
        easing.type: Config.easingStandard
    }

    NumberAnimation {
        id: memAnim
        target: root
        property: "memShown"
        duration: Config.durationReveal
        easing.type: Config.easingStandard
    }

    NumberAnimation {
        id: batAnim
        target: root
        property: "batShown"
        duration: Config.durationReveal
        easing.type: Config.easingStandard
    }

    function tween(anim, value) {
        anim.stop();
        anim.from = root[anim.property];
        anim.to = Math.max(0, Math.min(1, value));
        anim.start();
    }

    function reveal() {
        cpuAnim.stop();
        memAnim.stop();
        batAnim.stop();
        root.cpuShown = 0;
        root.memShown = 0;
        root.batShown = 0;
        tween(cpuAnim, root.cpuTarget);
        tween(memAnim, root.memTarget);
        tween(batAnim, root.batTarget);
    }

    onCpuTargetChanged: tween(cpuAnim, root.cpuTarget)
    onMemTargetChanged: tween(memAnim, root.memTarget)
    onBatTargetChanged: tween(batAnim, root.batTarget)
    onRevealActiveChanged: if (revealActive) reveal()

    Component.onCompleted: {
        if (revealActive) {
            reveal();
        } else {
            cpuAnim.stop();
            memAnim.stop();
            batAnim.stop();
            root.cpuShown = root.cpuTarget;
            root.memShown = root.memTarget;
            root.batShown = root.batTarget;
        }
    }

    onCpuShownChanged: canvas.requestPaint()
    onMemShownChanged: canvas.requestPaint()
    onBatShownChanged: canvas.requestPaint()
    onChargingChanged: canvas.requestPaint()
    onHasBatteryChanged: canvas.requestPaint()

    readonly property color batColor: {
        if (batShown <= 0.15 && !charging) return alertColor;
        if (batShown <= 0.30 && !charging) return Config.warningColor;
        return Config.batteryColor;
    }

    function tone(base, value) {
        const amount = Math.max(0, Math.min(1, (value - 0.8) / 0.15));
        return Qt.tint(base, Qt.rgba(root.alertColor.r, root.alertColor.g, root.alertColor.b, amount));
    }

    scale: area.pressed ? 0.88 : 1
    Behavior on scale { NumberAnimation { duration: Config.durationInstant; easing.type: Config.easingStandard } }

    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }

    Canvas {
        id: canvas

        anchors.fill: parent
        readonly property real cx: 12
        readonly property real cy: 12
        readonly property real startAngle: -Math.PI / 2

        onPaint: {
            const context = getContext("2d");
            context.reset();
            context.lineCap = "round";

            function ring(radius, width, value, color) {
                const sweep = Math.PI * 2 * Math.max(value, 0.03);
                context.strokeStyle = color;
                context.lineWidth = width;
                context.globalAlpha = 0.2;
                context.beginPath();
                context.arc(canvas.cx, canvas.cy, radius, 0, Math.PI * 2);
                context.stroke();
                context.globalAlpha = 1;
                context.beginPath();
                context.arc(canvas.cx, canvas.cy, radius, canvas.startAngle, canvas.startAngle + sweep);
                context.stroke();
            }

            function pie(radius, value, color) {
                const sweep = Math.PI * 2 * Math.max(value, 0.03);
                context.fillStyle = color;
                context.globalAlpha = 0.2;
                context.beginPath();
                context.arc(canvas.cx, canvas.cy, radius, 0, Math.PI * 2);
                context.fill();
                context.globalAlpha = 1;
                context.beginPath();
                context.moveTo(canvas.cx, canvas.cy);
                context.arc(canvas.cx, canvas.cy, radius, canvas.startAngle, canvas.startAngle + sweep);
                context.closePath();
                context.fill();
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

    function fixed(value, decimals) {
        return Number(value).toFixed(decimals === undefined ? 0 : decimals);
    }

    // The indicator is a three-ring summary, so its tooltip is the whole
    // system overview rather than the three values the rings happen to draw.
    // Disks are deliberately left out: there can be several of them and they
    // are the one thing you open the full status view for.
    //
    // Reads SystemStats, the same source the status meters use, so the two
    // never disagree. IslandModule keeps SystemStats polling while the island
    // is open on any view, which is what makes this live here.
    Tooltip {
        content: overviewTooltip
    }

    Component {
        id: overviewTooltip

        TooltipRows {
            title: "System"
            accent: Qt.alpha(Config.foregroundColor, 0.85)
            minContentWidth: 168

            // Rows with an empty value are dropped by TooltipRows, so absent
            // hardware simply does not appear
            rows: [
                { k: "CPU", v: root.fixed(SystemStats.cpu) + "%  ·  "
                    + root.fixed(SystemStats.cpuGhz, 1) + " GHz" },
                {
                    k: SystemStats.gpuKind === "intel" ? "iGPU" : "GPU",
                    v: !SystemStats.hasGpu ? ""
                        : root.fixed(SystemStats.gpu) + "%"
                          + (SystemStats.gpuVramTotalGb > 0
                              ? "  ·  " + root.fixed(SystemStats.gpuVramUsedGb, 1)
                                + " / " + root.fixed(SystemStats.gpuVramTotalGb, 1) + " GB"
                              : "")
                },
                { k: "Memory", v: root.fixed(SystemStats.ram) + "%  ·  "
                    + root.fixed(SystemStats.ramUsedGb, 1) + " / "
                    + root.fixed(SystemStats.ramTotalGb, 1) + " GB" },
                {
                    k: SystemStats.charging ? "Battery (charging)" : "Battery",
                    v: !SystemStats.hasBattery ? ""
                        : root.fixed(SystemStats.batPercent) + "%"
                          + (SystemStats.batWatts > 0
                              ? "  ·  " + root.fixed(SystemStats.batWatts, 1) + " W" : "")
                },
                {
                    k: "Temp",
                    v: SystemStats.cpuTemp <= 0 ? ""
                        : root.fixed(SystemStats.cpuTemp) + "°C"
                          + (SystemStats.gpuTemp > 0
                              ? "  ·  GPU " + root.fixed(SystemStats.gpuTemp) + "°C" : "")
                },
                { k: "Network", v: "↓ " + root.fixed(SystemStats.netDown * 8, 1)
                    + "  ↑ " + root.fixed(SystemStats.netUp * 8, 1) + " Mbit/s" }
            ]
        }
    }
}
