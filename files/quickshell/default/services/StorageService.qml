pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Removable storage tracker: polls lsblk for USB drives, SD cards and other
// removable disks. The service reports state and performs ejects; the
// storage alerts own the transitions and their content (see
// modules/alerts/views/StorageDevicesView.qml).
Singleton {
    id: root

    // disk path -> device, rebuilt whenever the block-device set changes
    property var snapshot: ({})

    // True once lsblk has produced a first usable snapshot: the drives
    // present then are the baseline, not a set of insertion events
    property bool ready: false

    // Last eject attempt, read by the alerts: "running", "ok" or "failed".
    // The revision bumps on every result so repeated failures still reach
    // the view even when the state string does not change
    property string ejectState: ""
    property string ejectName: ""
    property string ejectError: ""
    property int ejectRevision: 0

    // Raw output of the last poll; identical polls are ignored so the
    // snapshot (and every binding watching it) only changes for a reason
    property string lastOutput: ""

    function isRemovable(disk) {
        if (disk.type !== "disk")
            return false;

        const tran = (disk.tran || "").toLowerCase();

        // USB enclosures report usb even when rm is false; SD card readers
        // are mmc. rm also catches readers that expose neither.
        return tran === "usb" || tran === "mmc" || disk.rm === true;
    }

    function kind(disk) {
        const tran = (disk.tran || "").toLowerCase();
        if (tran === "usb")
            return "usb";
        if (tran === "mmc")
            return "sd";
        return "storage";
    }

    // The disk's own label if it has one, otherwise the first labelled
    // descendant (partitions usually carry the filesystem label)
    function labelFor(disk) {
        if (disk.label)
            return disk.label;

        const queue = [disk];
        while (queue.length > 0) {
            const node = queue.shift();
            if (node.label)
                return node.label;

            const children = node.children || [];
            for (let i = 0; i < children.length; i++)
                queue.push(children[i]);
        }

        return disk.name;
    }

    // Collects real mount entries, skipping swap pseudomounts, and the
    // device paths carrying them, recursively through partitions and lvm
    function collectMounts(node, mounts) {
        const points = node.mountpoints || [];
        for (let i = 0; i < points.length; i++) {
            const point = points[i];
            if (!point || point.startsWith("["))
                continue;
            mounts.push({ path: node.path, mountpoint: point });
        }

        const children = node.children || [];
        for (let i = 0; i < children.length; i++)
            collectMounts(children[i], mounts);
    }

    function consume(text) {
        const raw = (text || "").trim();
        if (!raw || raw === root.lastOutput)
            return;

        let parsed;
        try {
            parsed = JSON.parse(raw);
        } catch (e) {
            return;
        }

        root.lastOutput = raw;

        const next = {};
        const disks = parsed.blockdevices || [];
        for (let i = 0; i < disks.length; i++) {
            const disk = disks[i];
            if (!root.isRemovable(disk))
                continue;

            const mounts = [];
            root.collectMounts(disk, mounts);

            next[disk.path] = {
                path: disk.path,
                name: disk.name,
                label: root.labelFor(disk),
                kind: root.kind(disk),
                size: disk.size || "",
                mounted: mounts.length > 0,
                mountpoints: mounts.map(m => m.mountpoint),
                mountedPaths: mounts.map(m => m.path),
            };
        }

        root.snapshot = next;
        root.ready = true;
    }

    // Unmount every mounted partition of a device, then power it off. The
    // power-off is best effort: once the filesystems are unmounted the
    // drive is already safe to pull, and some readers do not support
    // power-off at all. A failed unmount is the eject failure the alert
    // reports.
    function eject(target) {
        if (ejecter.running)
            return;

        const devices = Object.keys(root.snapshot).map(key => root.snapshot[key]);
        let device = null;

        if (target) {
            device = devices.find(d =>
                d.path === target
                || d.name === target
                || d.label === target
                || d.path === "/dev/" + target
            ) || null;

            if (!device) {
                root.reportFailure(target, "drive not found");
                return;
            }
        } else {
            device = devices.find(d => d.mounted) || devices[0] || null;

            if (!device) {
                root.reportFailure("Drive", "no removable drive");
                return;
            }
        }

        root.ejectName = device.label || device.name || "Drive";
        root.ejectError = "";
        root.ejectState = "running";
        root.ejectRevision++;

        const script = [
            'command -v udisksctl >/dev/null 2>&1 || { echo "udisksctl not found" >&2; exit 127; }',
            'for path in "$@"; do udisksctl unmount -b "$path" || exit $?; done',
            'udisksctl power-off -b "$0" >/dev/null 2>&1 || true',
        ].join("\n");

        ejecter.exec(["sh", "-c", script, device.path].concat(device.mountedPaths));
    }

    function reportFailure(name, message) {
        root.ejectName = name || "Drive";
        root.ejectError = message;
        root.ejectState = "failed";
        root.ejectRevision++;
    }

    Process {
        id: poll

        command: [
            "lsblk", "--json", "--output",
            "NAME,PATH,TYPE,TRAN,RM,LABEL,MOUNTPOINTS,SIZE",
        ]

        stdout: StdioCollector {
            onStreamFinished: root.consume(text)
        }
    }

    // Block-device hotplug is kernel-side; lsblk polling catches it without
    // needing a long-lived udev monitor. One second is responsive enough
    // for a hand plugging in a drive and cheap enough to leave running
    Timer {
        interval: 1000
        running: true
        repeat: true
        triggeredOnStart: true

        onTriggered: if (!poll.running)
            poll.running = true
    }

    Process {
        id: ejecter

        stderr: StdioCollector { id: ejectStderr }

        onExited: function(exitCode, exitStatus) {
            if (exitCode === 0) {
                root.ejectState = "ok";
                root.ejectError = "";
            } else {
                const lines = (ejectStderr.text || "").trim().split("\n");
                root.ejectState = "failed";
                root.ejectError = (lines[lines.length - 1] || "eject failed").trim();
            }

            root.ejectRevision++;
        }
    }
}
