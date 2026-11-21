pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root

    // The backlight device sysfs reports (/sys/class/backlight/<name>),
    // discovered once at startup since the name varies per hardware;
    // empty when the machine exposes no backlight (desktop monitors)
    property string device: ""

    // The device's brightness ceiling, from max_brightness; 0 until the
    // device is known and read
    property int max: 0

    // Brightness as last read from the device, -1 until the first read
    property int brightness: -1

    // True once the device is known and has given a first reading: the
    // OSD treats that reading as the starting state, not an event
    readonly property bool ready: root.device !== "" && root.max > 0 && root.brightness >= 0

    // Brightness as a fraction of the ceiling, 0..1
    readonly property real level: root.ready ? root.brightness / root.max : 0

    // The device path: `ls -d` keeps the full path, unlike the lid scan
    // which only needs the child name
    Process {
        id: scan

        command: ["sh", "-c", "ls -d /sys/class/backlight/* 2>/dev/null | head -n 1"]
        running: true

        stdout: StdioCollector {
            onStreamFinished: root.device = text.trim()
        }
    }

    FileView {
        id: maxFile

        path: root.device ? root.device + "/max_brightness" : ""

        onLoaded: root.max = parseInt(text())
    }

    FileView {
        id: brightnessFile

        path: root.device ? root.device + "/brightness" : ""

        onLoaded: root.brightness = parseInt(text())
    }

    // sysfs does not emit inotify events on attribute writes, so the
    // files are polled like LidService polls the lid state. Brightness
    // moves at human speed (key repeats, a script stepping it), so a
    // 200ms tick is responsive without being wasteful
    Timer {
        interval: 200
        running: true
        repeat: true

        onTriggered: {
            if (!root.device)
                return;
            maxFile.reload();
            brightnessFile.reload();
        }
    }

    // Writes go through brightnessctl, the tool the brightness keybinds
    // use: the sysfs attributes are root-owned and this shell is not
    function setLevel(fraction: real): void {
        if (!root.device)
            return;

        const clamped = Math.max(0, Math.min(1, fraction));
        setter.command = ["brightnessctl", "--device", root.device, "set", Math.round(clamped * 100) + "%"];
        setter.running = true;
    }

    Process {
        id: setter
    }
}
