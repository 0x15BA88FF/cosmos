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

    // The same device as brightnessctl names it: the last path segment, and
    // nothing else.
    //
    // **The two are not interchangeable, and conflating them is why this
    // slider did nothing for as long as it existed.** The FileViews below read
    // sysfs and need the full path; `brightnessctl --device` takes a *name* and
    // answers "Device '/sys/class/backlight/intel_backlight' not found" to a
    // path. So every write this service made failed, the optimistic value held
    // for the length of `writeHold`, and then the poll read the device back and
    // the control snapped to where it had been — "it doesn't change and it just
    // resets after", exactly.
    //
    // Nothing surfaced it because nothing could: the failure is a line on
    // brightnessctl's stdout, the Process collects no output, and a *write* that
    // names no device still exits 0. (A `get` exits 1, which is how it was
    // finally pinned down.) Hence `writeFailed` below — the service now reads
    // its own tool's complaint rather than assuming a spawn is a success.
    readonly property string deviceName: {
        const path = String(root.device ?? "");
        if (path === "")
            return "";

        const at = path.lastIndexOf("/");
        return at >= 0 ? path.slice(at + 1) : path;
    }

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

        // The device is the source of truth, with one short exception: a
        // request still being written (see setLevel) holds the poll off, so a
        // tick landing between the request and brightnessctl applying it does
        // not snap the value back to the old reading for a frame.
        //
        // The hold is a timer and nothing clears it early, so the device
        // always wins again a moment later. That is what keeps this from
        // being a local copy that can drift: there is no path where a
        // requested value survives its own write failing.
        onLoaded: {
            if (writeHold.running)
                return;

            root.brightness = parseInt(text());
        }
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

    // How long one brightnessctl write is given before another may follow.
    //
    // Unlike volume and mute — property writes on a bound pipewire node —
    // every brightness write is a *subprocess*, and a drag produces one
    // request per frame. Unthrottled that is ~60 process spawns a second for
    // a gesture whose visible result only has to keep up with a finger.
    //
    // Leading-edge, so the first request of a gesture goes out immediately
    // and the control never feels like it is waiting; the trailing write
    // below is what guarantees the value the drag finished on is the value
    // the device ends up at.
    readonly property int writeInterval: 60

    // The most recent requested fraction, or -1 when nothing is waiting to
    // be written
    property real pendingLevel: -1

    // Writes go through brightnessctl, the tool the brightness keybinds
    // use: the sysfs attributes are root-owned and this shell is not
    function setLevel(fraction: real): void {
        if (!root.device || root.max <= 0)
            return;

        const clamped = Math.max(0, Math.min(1, fraction));

        // Show the request straight away. The poll is on a 200ms tick, so
        // without this the control would trail the cursor by up to a tick on
        // every drag — see the hold in brightnessFile.onLoaded for why this
        // cannot become a value that outlives its write.
        root.brightness = Math.round(clamped * root.max);
        writeHold.restart();

        // Mid-gesture: remember the latest request and let the throttle's own
        // timeout send it, so a drag collapses into one write per interval
        // instead of one per frame.
        if (throttle.running) {
            root.pendingLevel = clamped;
            return;
        }

        root.write(clamped);
        throttle.restart();
    }

    function write(fraction: real): void {
        if (root.deviceName === "")
            return;

        setter.command = ["brightnessctl", "--device", root.deviceName,
                          "set", Math.round(fraction * 100) + "%"];
        setter.running = true;
    }

    // Holds the trailing edge: when the interval ends with a request waiting,
    // that request is written and the window opens again, so a drag keeps
    // issuing one write per interval and the *last* value always lands
    Timer {
        id: throttle

        interval: root.writeInterval
        repeat: false

        onTriggered: {
            if (root.pendingLevel < 0)
                return;

            const level = root.pendingLevel;
            root.pendingLevel = -1;
            root.write(level);
            throttle.restart();
        }
    }

    // Covers a request from the moment it is made until brightnessctl has had
    // time to apply it and the next poll can read it back. Comfortably longer
    // than the write interval and one poll tick, so it spans a whole drag and
    // expires shortly after it ends.
    Timer {
        id: writeHold

        interval: 500
        repeat: false
    }

    // Whether the last write was refused, and by what. Held rather than only
    // logged so the panel can say so: a slider that silently will not move is
    // the worst of the three possible states, and the other two ("it moved" and
    // "there is no backlight") are already visible.
    property string writeFailed: ""

    Process {
        id: setter

        // brightnessctl prints its complaint and exits 0 on a failed *set*, so
        // the exit code is not the signal — the output is. Collected rather than
        // discarded for exactly that reason.
        stdout: StdioCollector {
            onStreamFinished: {
                const output = String(text);

                root.writeFailed = output.includes("not found")
                    ? output.trim().split("\n")[0] : "";
            }
        }

        stderr: StdioCollector {
            onStreamFinished: {
                const output = String(text).trim();
                if (output !== "")
                    root.writeFailed = output.split("\n")[0];
            }
        }
    }

    IpcHandler {
        target: "backlight"

        // quickshell ipc call backlight set 50
        function set(percent: int): void {
            root.setLevel(Math.max(0, Math.min(100, percent)) / 100);
        }

        function step(delta: int): void {
            root.setLevel(root.level + delta / 100);
        }

        function state(): string {
            return JSON.stringify({
                device: root.device,
                deviceName: root.deviceName,
                ready: root.ready,
                max: root.max,
                brightness: root.brightness,
                level: Math.round(root.level * 100) / 100,
                writeFailed: root.writeFailed
            });
        }
    }
}
