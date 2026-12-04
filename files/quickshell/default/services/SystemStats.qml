pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower

Singleton {
    id: root

    // Bound by StatusView to the existing dynamic-island visibility state.
    property bool active: false

    // Auto-detected real filesystems and their latest usage, keyed by mount
    property var diskMounts: []
    property var diskStats: ({})
    readonly property var realFilesystems: [
        "ext2", "ext3", "ext4", "btrfs", "xfs", "zfs", "f2fs",
        "bcachefs", "vfat", "exfat", "ntfs", "ntfs3"
    ]

    property real cpu: 0
    property string cores: ""
    property real cpuGhz: 0
    property real load1: 0
    property real cpuTemp: 0
    property real ram: 0
    property real ramUsedGb: 0
    property real ramTotalGb: 0
    property real ramCachedGb: 0
    property real swapUsedGb: 0
    property real swapTotalGb: 0
    property string gpuKind: ""
    readonly property bool hasGpu: gpuKind !== ""
    property real gpu: 0
    property real gpuClockMhz: 0
    property real gpuMaxClockMhz: 0
    property real gpuVramUsedGb: 0
    property real gpuVramTotalGb: 0
    property real gpuTemp: 0
    property real gpuPower: 0
    property real netDown: 0
    property real netUp: 0

    readonly property var battery: UPower.displayDevice
    readonly property bool hasBattery: battery !== null && battery.isPresent
    readonly property real batPercent: !hasBattery ? 0 : (battery.percentage > 1 ? battery.percentage : battery.percentage * 100)
    readonly property bool charging: hasBattery && battery.state === UPowerDeviceState.Charging
    readonly property real batWatts: hasBattery ? Math.abs(battery.changeRate) : 0

    property var previousCpu: null
    property var previousNetwork: null
    property var previousIntelGpu: null
    property string cpuTempPath: ""

    function number(value) {
        const parsed = Number(value);
        return isFinite(parsed) ? parsed : 0;
    }

    function sameList(a, b) {
        if (!a || !b || a.length !== b.length)
            return false;
        for (let i = 0; i < a.length; i++) {
            if (a[i] !== b[i])
                return false;
        }
        return true;
    }

    function batteryTimeText() {
        if (!hasBattery)
            return "--";
        const seconds = charging ? battery.timeToFull : battery.timeToEmpty;
        if (!seconds || seconds <= 0)
            return "--";
        return Math.floor(seconds / 3600) + "h " + Math.floor((seconds % 3600) / 60) + "m";
    }

    function pollCpu() {
        const fields = statFile.text().split("\n")[0].trim().split(/\s+/).slice(1).map(number);
        if (fields.length < 5)
            return;
        const idle = fields[3] + fields[4];
        const total = fields.reduce((sum, field) => sum + field, 0);
        if (previousCpu) {
            const elapsed = total - previousCpu.total;
            const idleElapsed = idle - previousCpu.idle;
            if (elapsed > 0)
                cpu = 100 * (1 - idleElapsed / elapsed);
        }
        previousCpu = { total: total, idle: idle };
    }

    function pollMemory() {
        const values = {};
        const lines = memFile.text().split("\n");
        for (let i = 0; i < lines.length; i++) {
            const colon = lines[i].indexOf(":");
            if (colon > 0)
                values[lines[i].slice(0, colon)] = parseInt(lines[i].slice(colon + 1), 10) || 0;
        }
        const kbPerGb = 1048576;
        ramTotalGb = values.MemTotal / kbPerGb;
        ramUsedGb = (values.MemTotal - values.MemAvailable) / kbPerGb;
        ramCachedGb = values.Cached / kbPerGb;
        ram = ramTotalGb > 0 ? 100 * ramUsedGb / ramTotalGb : 0;
        swapTotalGb = values.SwapTotal / kbPerGb;
        swapUsedGb = (values.SwapTotal - values.SwapFree) / kbPerGb;
    }

    function pollNetwork() {
        const now = Date.now();
        let received = 0;
        let sent = 0;
        const lines = netFile.text().split("\n");
        for (let i = 2; i < lines.length; i++) {
            const parts = lines[i].trim().split(/[:\s]+/);
            if (parts.length < 10 || parts[0] === "lo")
                continue;
            received += number(parts[1]);
            sent += number(parts[9]);
        }
        if (previousNetwork) {
            const seconds = (now - previousNetwork.time) / 1000;
            if (seconds > 0) {
                netDown = Math.max(0, received - previousNetwork.received) / seconds / 1000000;
                netUp = Math.max(0, sent - previousNetwork.sent) / seconds / 1000000;
            }
        }
        previousNetwork = { received: received, sent: sent, time: now };
    }

    FileView {
        id: statFile
        path: "/proc/stat"
        onLoaded: if (root.active) root.pollCpu()
    }
    FileView {
        id: memFile
        path: "/proc/meminfo"
        onLoaded: if (root.active) root.pollMemory()
    }
    FileView {
        id: netFile
        path: "/proc/net/dev"
        onLoaded: if (root.active) root.pollNetwork()
    }
    FileView {
        id: cpuTempFile
        // An empty path unloads the FileView; /dev/null would only be read
        // while no hwmon temp file has been found yet, and it is a character
        // device, which FileView rejects with "Not a file"
        path: root.cpuTempPath
        onLoaded: if (root.active) root.cpuTemp = root.number(text()) / 1000
    }

    Process {
        running: true
        command: ["sh", "-c", "nproc | awk '{print $1 \"C\"}'"]
        stdout: StdioCollector { onStreamFinished: root.cores = text.trim() }
    }

    Process {
        running: true
        command: ["sh", "-c", "for h in /sys/class/hwmon/hwmon*; do n=$(cat \"$h/name\" 2>/dev/null); case $n in k10temp|coretemp|zenpower) [ -r \"$h/temp1_input\" ] && { echo \"$h/temp1_input\"; break; };; esac; done"]
        stdout: StdioCollector { onStreamFinished: root.cpuTempPath = text.trim() }
    }

    Process {
        id: cpuInfoProc
        command: ["sh", "-c", "awk '/cpu MHz/ {sum += $4; n++} END {if (n) print sum / n}' /proc/cpuinfo; awk '{print $1}' /proc/loadavg"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n");
                root.cpuGhz = root.number(lines[0]) / 1000;
                root.load1 = root.number(lines[1]);
            }
        }
    }

    Process {
        id: dfProc
        // Fetch once immediately at startup, independent of `active`: the
        // disk gauges in StatusView sit in the same Row as every meter after
        // them, so the first time the view opens with diskMounts still
        // empty, the Row lays out battery/temperature/network at the wrong
        // x — right up until this first poll resolves and shifts them into
        // place. Running once up front means that's already settled before
        // anyone can open the view.
        running: true
        command: ["sh", "-c", "df -B1 --output=source,target,used,size,fstype 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n");
                const stats = {};
                const mounts = [];
                for (let i = 1; i < lines.length; i++) {
                    const parts = lines[i].trim().split(/\s+/);
                    if (parts.length < 5 || !root.realFilesystems.includes(parts[4]))
                        continue;
                    const mount = parts[1];
                    // Boot partitions are not useful at a glance; the
                    // status view only wants the user-visible filesystems
                    if (mount === "/boot" || mount.startsWith("/boot/"))
                        continue;
                    if (stats[mount] !== undefined)
                        continue;
                    const used = root.number(parts[2]);
                    const total = root.number(parts[3]);
                    stats[mount] = {
                        mount: mount,
                        usedGb: used / 1e9,
                        totalGb: total / 1e9,
                        percent: total > 0 ? 100 * used / total : 0
                    };
                    mounts.push(mount);
                }
                mounts.sort((a, b) => a === "/" ? -1 : b === "/" ? 1 : a.localeCompare(b));
                root.diskStats = stats;
                if (!root.sameList(root.diskMounts, mounts))
                    root.diskMounts = mounts;
            }
        }
    }

    Process {
        running: true
        command: ["sh", "-c", "if command -v nvidia-smi >/dev/null 2>&1; then echo nvidia; elif compgen -G '/sys/class/drm/card*/device/gpu_busy_percent' >/dev/null; then echo amd; elif compgen -G '/sys/class/drm/card*/gt/gt0/rps_cur_freq_mhz' >/dev/null; then echo intel; fi"]
        stdout: StdioCollector { onStreamFinished: root.gpuKind = text.trim() }
    }

    Process {
        id: nvidiaProc
        command: ["nvidia-smi", "--query-gpu=utilization.gpu,memory.used,memory.total,temperature.gpu,power.draw", "--format=csv,noheader,nounits"]
        stdout: StdioCollector {
            onStreamFinished: {
                const values = text.trim().split(",").map(root.number);
                root.gpu = values[0];
                root.gpuVramUsedGb = values[1] / 1024;
                root.gpuVramTotalGb = values[2] / 1024;
                root.gpuTemp = values[3];
                root.gpuPower = values[4];
            }
        }
    }

    Process {
        id: amdProc
        command: ["sh", "-c", "d=$(for p in /sys/class/drm/card*/device/gpu_busy_percent; do [ -r \"$p\" ] && { dirname \"$p\"; break; }; done); [ -n \"$d\" ] || exit; h=$(find \"$d/hwmon\" -name temp1_input -printf '%h\\n' 2>/dev/null | head -n1); printf '%s\\n' \"$(cat \"$d/gpu_busy_percent\")\" \"$(cat \"$d/mem_info_vram_used\" 2>/dev/null)\" \"$(cat \"$d/mem_info_vram_total\" 2>/dev/null)\" \"$(cat \"$h/temp1_input\" 2>/dev/null)\" \"$(cat \"$h/power1_average\" 2>/dev/null)\""]
        stdout: StdioCollector {
            onStreamFinished: {
                const values = text.trim().split("\n").map(root.number);
                root.gpu = values[0];
                root.gpuVramUsedGb = values[1] / 1e9;
                root.gpuVramTotalGb = values[2] / 1e9;
                root.gpuTemp = values[3] / 1000;
                root.gpuPower = values[4] / 1000000;
            }
        }
    }

    Process {
        id: intelProc
        command: ["sh", "-c", "gt=$(compgen -G '/sys/class/drm/card*/gt/gt0' | head -n1); [ -n \"$gt\" ] || exit 1; printf '%s %s %s\\n' \"$(cat \"$gt/rps_cur_freq_mhz\" 2>/dev/null || echo 0)\" \"$(cat \"$gt/rps_max_freq_mhz\" 2>/dev/null || echo 0)\" \"$(cat \"$gt/rc6_residency_ms\" 2>/dev/null || echo -1)\""]
        stdout: StdioCollector {
            onStreamFinished: {
                const values = text.trim().split(/\s+/).map(root.number);
                if (values.length < 3)
                    return;

                const now = Date.now();
                root.gpuClockMhz = values[0];
                root.gpuMaxClockMhz = values[1];
                const rc6 = values[2];

                if (root.previousIntelGpu && rc6 >= 0 && rc6 >= root.previousIntelGpu.rc6) {
                    const elapsed = now - root.previousIntelGpu.time;
                    const idle = rc6 - root.previousIntelGpu.rc6;
                    if (elapsed > 0)
                        root.gpu = Math.max(0, Math.min(100, 100 * (1 - idle / elapsed)));
                } else if (values[1] > 0) {
                    // No RC6 counter: fall back to the clock ratio
                    root.gpu = Math.max(0, Math.min(100, 100 * values[0] / values[1]));
                }

                root.previousIntelGpu = { rc6: rc6, time: now };
                root.gpuVramUsedGb = 0;
                root.gpuVramTotalGb = 0;
                root.gpuTemp = 0;
                root.gpuPower = 0;
            }
        }
    }

    Timer {
        interval: 2000
        running: root.active
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            statFile.reload();
            memFile.reload();
            netFile.reload();
            cpuTempFile.reload();
            cpuInfoProc.running = true;
            dfProc.running = true;
            if (root.gpuKind === "nvidia")
                nvidiaProc.running = true;
            else if (root.gpuKind === "amd")
                amdProc.running = true;
            else if (root.gpuKind === "intel")
                intelProc.running = true;
        }
    }
}
