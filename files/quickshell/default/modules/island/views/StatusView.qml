import QtQuick

import "../../../config"
import "../../../services"
import "../../common"

Item {
    id: root

    readonly property int size: 40
    readonly property bool showTemp: true
    readonly property bool showNet: true
    readonly property int netScale: 30
    property string openDiskTooltip: ""

    // Local meter padding: horizontal gap between the pill edge and the
    // first/last meter, plus the vertical room above/below the row. Tighten
    // these to shrink the status pill around its meters
    readonly property int horizontalPadding: Math.round(size * 0.15)
    readonly property int verticalPadding: Math.round(size * 0.15)
    readonly property bool active: IslandService.shown && IslandService.view === "status"

    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight
    width: row.implicitWidth
    height: row.implicitHeight

    readonly property bool tooltipOpen: cpu.tooltipOpen || gpu.tooltipOpen || memory.tooltipOpen
        || root.openDiskTooltip !== "" || battery.tooltipOpen || temperature.tooltipOpen
        || network.tooltipOpen

    function fixed(value, decimals) {
        return Number(value).toFixed(decimals === undefined ? 0 : decimals);
    }

    // Clicks on the meters are content, not empty space: consume them with
    // an exclusive grab so they never fall through to the island's backdrop
    // dismissal handler
    TapHandler {
        gesturePolicy: TapHandler.ReleaseWithinBounds
    }

    Row {
        id: row

        MetricGauge {
            id: cpu
            size: root.size
            revealActive: root.active
            title: "CPU"
            value: SystemStats.cpu
            accent: Thresholds.color(SystemStats.cpu, Config.cpuColor)
            glow: Thresholds.glow(SystemStats.cpu)
            iconName: "cpu"
            valueText: root.fixed(SystemStats.cpu)
            rows: [
                { k: "Usage", v: root.fixed(SystemStats.cpu) + "%" },
                { k: "Cores", v: SystemStats.cores },
                { k: "Clock", v: root.fixed(SystemStats.cpuGhz, 1) + " GHz" },
                { k: "Load avg", v: root.fixed(SystemStats.load1, 2) }
            ]
        }

        MetricGauge {
            id: gpu
            size: root.size
            revealActive: root.active
            shown: SystemStats.hasGpu
            title: SystemStats.gpuKind === "intel" ? "iGPU" : "GPU"
            value: SystemStats.gpu
            accent: Thresholds.color(SystemStats.gpu, Config.gpuColor)
            glow: Thresholds.glow(SystemStats.gpu)
            iconName: "gpu"
            valueText: root.fixed(SystemStats.gpu)
            rows: SystemStats.gpuKind === "intel" ? [
                { k: "Busy", v: root.fixed(SystemStats.gpu) + "%" },
                { k: "Clock", v: root.fixed(SystemStats.gpuClockMhz) + " MHz" },
                { k: "Max", v: root.fixed(SystemStats.gpuMaxClockMhz) + " MHz" },
                { k: "Driver", v: "Intel" }
            ] : [
                { k: "Usage", v: root.fixed(SystemStats.gpu) + "%" },
                { k: "VRAM", v: root.fixed(SystemStats.gpuVramUsedGb, 1) + " / " + root.fixed(SystemStats.gpuVramTotalGb, 1) + " GB" },
                { k: "Temp", v: root.fixed(SystemStats.gpuTemp) + "°C" },
                { k: "Power", v: root.fixed(SystemStats.gpuPower) + " W" }
            ]
        }

        MetricGauge {
            id: memory
            size: root.size
            revealActive: root.active
            title: "Memory"
            value: SystemStats.ram
            accent: Thresholds.color(SystemStats.ram, Config.ramColor)
            glow: Thresholds.glow(SystemStats.ram)
            iconName: "memory-stick"
            valueText: root.fixed(SystemStats.ram)
            rows: [
                { k: "Used", v: root.fixed(SystemStats.ramUsedGb, 1) + " / " + root.fixed(SystemStats.ramTotalGb, 1) + " GB" },
                { k: "Cached", v: root.fixed(SystemStats.ramCachedGb, 1) + " GB" },
                { k: "Swap", v: root.fixed(SystemStats.swapUsedGb, 1) + " / " + root.fixed(SystemStats.swapTotalGb, 1) + " GB" }
            ]
        }

        Repeater {
            model: SystemStats.diskMounts

            delegate: MetricGauge {
                required property string modelData

                readonly property var stat: SystemStats.diskStats[modelData] || null

                size: root.size
            revealActive: root.active
                shown: stat !== null
                title: "Disk " + modelData
                value: stat ? stat.percent : 0
                accent: Thresholds.color(stat ? stat.percent : 0, Config.diskColor)
                glow: stat ? Thresholds.glow(stat.percent) : false
                iconName: "hard-drive"
                valueText: root.fixed(stat ? stat.percent : 0)
                rows: stat ? [
                    { k: "Mount", v: modelData },
                    { k: "Used", v: root.fixed(stat.usedGb) + " / " + root.fixed(stat.totalGb) + " GB" },
                    { k: "Free", v: root.fixed(stat.totalGb - stat.usedGb) + " GB" }
                ] : []

                onTooltipOpenChanged: {
                    if (tooltipOpen)
                        root.openDiskTooltip = modelData;
                    else if (root.openDiskTooltip === modelData)
                        root.openDiskTooltip = "";
                }

                Component.onDestruction: {
                    if (root.openDiskTooltip === modelData)
                        root.openDiskTooltip = "";
                }
            }
        }

        MetricGauge {
            id: battery
            size: root.size
            revealActive: root.active
            shown: SystemStats.hasBattery
            title: "Battery"
            value: SystemStats.batPercent
            accent: Thresholds.batteryColor(SystemStats.batPercent, SystemStats.charging, Config.batteryColor)
            glow: !SystemStats.charging && SystemStats.batPercent <= 10
            iconName: SystemStats.charging ? "zap" : "battery"
            valueText: root.fixed(SystemStats.batPercent)
            rows: [
                { k: "Charge", v: root.fixed(SystemStats.batPercent) + "%" },
                { k: "Status", v: SystemStats.charging ? "Charging" : "Discharging" },
                { k: SystemStats.charging ? "Full in" : "Remaining", v: SystemStats.batteryTimeText() },
                { k: "Draw", v: root.fixed(SystemStats.batWatts, 1) + " W" }
            ]
        }

        MetricGauge {
            id: temperature
            size: root.size
            revealActive: root.active
            shown: root.showTemp
            title: "Temperature"
            value: SystemStats.cpuTemp
            accent: Thresholds.tempColor(SystemStats.cpuTemp, Config.tempColor)
            glow: Thresholds.glow(SystemStats.cpuTemp)
            iconName: "thermometer"
            valueText: root.fixed(SystemStats.cpuTemp)
            unitText: "°"
            rows: SystemStats.gpuTemp > 0 ? [
                { k: "CPU", v: root.fixed(SystemStats.cpuTemp) + "°C" },
                { k: "GPU", v: root.fixed(SystemStats.gpuTemp) + "°C" }
            ] : [
                { k: "CPU", v: root.fixed(SystemStats.cpuTemp) + "°C" }
            ]
        }

        MetricGauge {
            id: network
            size: root.size
            revealActive: root.active
            shown: root.showNet
            title: "Network"
            value: Math.min(100, SystemStats.netDown / root.netScale * 100)
            accent: Config.networkColor
            glow: false
            iconName: "network"
            valueText: root.fixed(SystemStats.netDown, SystemStats.netDown < 10 ? 1 : 0)
            unitText: "M"
            rows: [
                { k: "Down", v: root.fixed(SystemStats.netDown * 8, 1) + " Mbit/s" },
                { k: "Up", v: root.fixed(SystemStats.netUp * 8, 1) + " Mbit/s" }
            ]
        }
    }

}
