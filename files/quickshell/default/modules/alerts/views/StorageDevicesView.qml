import QtQuick
import QtQuick.Layouts
import Quickshell.Io

import "../../../config"
import "../../../services"
import "../../common"

// The storage alerts: pills that pop for removable storage coming and
// going — a USB drive plugged in, an SD card or other disk inserted, a
// filesystem mounted, the drive becoming safe to remove after unmounting,
// and a failed eject. One view owns the whole family, since the trigger is
// shared: a path-diff of StorageService.snapshot between one poll and the
// next. The startup population is the baseline, never a set of events.
Item {
    id: root

    readonly property var snapshot: StorageService.snapshot

    // The previous snapshot; null until the first poll lands, so drives
    // present at startup never count as insertions
    property var previous: null

    // Names read by the cards; a revived card shows the latest event's
    // drive instead of stale content
    property string pluggedName: ""
    property string insertedName: ""
    property string insertedKind: "storage"
    property string mountedName: ""
    property string safeName: ""
    property string failedName: ""

    function labelFor(device) {
        return device.label || device.name || "removable drive";
    }

    // Stand-in name for test pushes: the first removable drive, if any
    function currentName() {
        const devices = Object.keys(root.snapshot).map(key => root.snapshot[key]);
        return devices.length > 0 ? root.labelFor(devices[0]) : "removable drive";
    }

    function insertedTitle() {
        return root.insertedKind === "sd" ? "SD Card Inserted" : "Storage Inserted";
    }

    onSnapshotChanged: {
        const now = root.snapshot;

        if (root.previous === null) {
            root.previous = now;
            return;
        }

        const before = root.previous;

        for (const key in now) {
            const device = now[key];
            const old = before[key];

            if (!old) {
                if (device.kind === "usb") {
                    root.pluggedName = root.labelFor(device);
                    AlertService.push("usb-plugged");
                } else {
                    root.insertedName = root.labelFor(device);
                    root.insertedKind = device.kind;
                    AlertService.push("storage-inserted");
                }

                // A drive can appear already mounted; announce the mount
                // too, so the card is not skipped when a file manager won
                // the race against the poll
                if (device.mounted) {
                    root.mountedName = root.labelFor(device);
                    AlertService.push("storage-mounted");
                }

                continue;
            }

            if (!old.mounted && device.mounted) {
                root.mountedName = root.labelFor(device);
                AlertService.beginClose("storage-safe-to-remove");
                AlertService.push("storage-mounted");
            } else if (old.mounted && !device.mounted) {
                root.safeName = root.labelFor(device);
                AlertService.beginClose("storage-mounted");
                AlertService.push("storage-safe-to-remove");
            }
        }

        for (const key in before) {
            if (key in now)
                continue;

            // A drive leaving falsifies its insertion and mount cards, and
            // any safe card: the next insert is a fresh event and the stale
            // one is no longer true
            const old = before[key];
            AlertService.beginClose("storage-mounted");
            AlertService.beginClose("storage-safe-to-remove");
            AlertService.beginClose(old.kind === "usb" ? "usb-plugged" : "storage-inserted");
        }

        root.previous = now;
    }

    // The eject result lives in the service; success is announced here as
    // well as by the unmount diff so the safe card appears without waiting
    // for the next poll. Failure closes any stale safe card
    Connections {
        target: StorageService

        function onEjectRevisionChanged() {
            if (StorageService.ejectState === "failed") {
                root.failedName = StorageService.ejectName || root.currentName();
                AlertService.beginClose("storage-safe-to-remove");
                AlertService.push("storage-eject-failed");
            } else if (StorageService.ejectState === "ok") {
                root.safeName = StorageService.ejectName || root.currentName();
                AlertService.push("storage-safe-to-remove");
            }
        }
    }

    // The USB-drive alert's card content: a one-liner that fills the shared alert width
    Component {
        id: pluggedCard

        RowLayout {
            spacing: 8

            Icon {
                name: "usb"
                size: 16
                color: Config.blueColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "USB Drive"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: root.pluggedName || "plugged in"
                color: Config.foregroundColor
                opacity: 0.45
                font.pixelSize: 13
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignRight
                verticalAlignment: Text.AlignVCenter
                Layout.fillWidth: true
            }
        }
    }

    Component {
        id: insertedCard

        RowLayout {
            spacing: 8

            Icon {
                name: "memory-stick"
                size: 16
                color: Config.blueColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: root.insertedTitle()
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: root.insertedName || "removable drive"
                color: Config.foregroundColor
                opacity: 0.45
                font.pixelSize: 13
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignRight
                verticalAlignment: Text.AlignVCenter
                Layout.fillWidth: true
            }
        }
    }

    Component {
        id: mountedCard

        RowLayout {
            spacing: 8

            Icon {
                name: "hard-drive"
                size: 16
                color: Config.greenColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Drive Mounted"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: root.mountedName || "removable drive"
                color: Config.foregroundColor
                opacity: 0.45
                font.pixelSize: 13
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignRight
                verticalAlignment: Text.AlignVCenter
                Layout.fillWidth: true
            }
        }
    }

    Component {
        id: safeCard

        RowLayout {
            spacing: 8

            Icon {
                name: "circle-check"
                size: 16
                color: Config.greenColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Safe to Remove"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: root.safeName || "removable drive"
                color: Config.foregroundColor
                opacity: 0.45
                font.pixelSize: 13
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignRight
                verticalAlignment: Text.AlignVCenter
                Layout.fillWidth: true
            }
        }
    }

    Component {
        id: failedCard

        RowLayout {
            spacing: 8

            Icon {
                name: "triangle-alert"
                size: 16
                color: Config.dangerColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Eject Failed"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: root.failedName || "drive is still in use"
                color: Config.foregroundColor
                opacity: 0.45
                font.pixelSize: 13
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignRight
                verticalAlignment: Text.AlignVCenter
                Layout.fillWidth: true
            }
        }
    }

    Component.onCompleted: {
        AlertService.register("usb-plugged", pluggedCard, AlertService.low);
        AlertService.register("storage-inserted", insertedCard, AlertService.low);
        AlertService.register("storage-mounted", mountedCard, AlertService.low);
        AlertService.register("storage-safe-to-remove", safeCard, AlertService.normal);
        AlertService.register("storage-eject-failed", failedCard, AlertService.normal);
    }

    // Namespaced under alert- so per-alert targets never collide with
    // other modules or other alerts' subjects
    IpcHandler {
        target: "alert-usb-plugged"

        // quickshell ipc call alert-usb-plugged display "SanDisk"
        function display(name: string): void {
            root.pluggedName = name || root.currentName();
            AlertService.push("usb-plugged");
        }
    }

    IpcHandler {
        target: "alert-storage-inserted"

        // quickshell ipc call alert-storage-inserted display "SD Card"
        function display(name: string): void {
            root.insertedName = name || root.currentName();
            AlertService.push("storage-inserted");
        }
    }

    IpcHandler {
        target: "alert-storage-mounted"

        // quickshell ipc call alert-storage-mounted display "SanDisk"
        function display(name: string): void {
            root.mountedName = name || root.currentName();
            AlertService.push("storage-mounted");
        }
    }

    IpcHandler {
        target: "alert-storage-safe-to-remove"

        // quickshell ipc call alert-storage-safe-to-remove display "SanDisk"
        function display(name: string): void {
            root.safeName = name || root.currentName();
            AlertService.push("storage-safe-to-remove");
        }
    }

    IpcHandler {
        target: "alert-storage-eject-failed"

        // quickshell ipc call alert-storage-eject-failed display "SanDisk"
        function display(name: string): void {
            root.failedName = name || root.currentName();
            AlertService.push("storage-eject-failed");
        }
    }

    IpcHandler {
        target: "storage"

        // Unmount (and power off) a removable drive. Pass a path, kernel
        // name or label, or leave it empty for the most recently mounted
        // drive:
        //
        //   quickshell ipc call storage eject "SanDisk"
        //   quickshell ipc call storage eject ""
        function eject(target: string): void {
            StorageService.eject(target);
        }
    }
}
