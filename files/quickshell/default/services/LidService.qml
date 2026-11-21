pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root

    // ACPI lid state: /proc/acpi/button/lid/<device>/state carries a
    // "state: closed|open" line. The device name (LID0 on most machines)
    // is discovered once at startup since it varies per hardware
    property string lidDevice: ""

    // "closed" / "open" as last read from the state file; empty until the
    // first successful read or when the machine exposes no lid at all
    property string state: ""

    // True while the lid is closed. A machine without an ACPI lid reads
    // as permanently open, so lid alerts simply never fire there
    readonly property bool closed: simulatedClosed !== null ? simulatedClosed : state === "closed"

    // Demo override for the lid alerts: when set, it replaces the real
    // state so the open/close transitions can be walked through without
    // physically moving the lid. Driven over IPC below
    property var simulatedClosed: null

    Process {
        id: scan

        command: ["sh", "-c", "ls /proc/acpi/button/lid 2>/dev/null | head -n 1"]
        running: true

        stdout: StdioCollector {
            onStreamFinished: {
                const name = text.trim();
                if (name)
                    root.lidDevice = name;
            }
        }
    }

    FileView {
        id: lidFile

        path: root.lidDevice ? "/proc/acpi/button/lid/" + root.lidDevice + "/state" : ""

        onLoaded: {
            const m = text().match(/state:\s*(\S+)/);
            if (m)
                root.state = m[1];
        }
    }

    // procfs does not emit inotify events on state changes, so the file is
    // polled like SystemService polls /proc/stat. Lid transitions are
    // human-speed, half a second is plenty responsive and cheap
    Timer {
        interval: 500
        running: true
        repeat: true

        onTriggered: {
            if (root.lidDevice)
                lidFile.reload();
        }
    }

    // Lid simulation IPC for demoing the alerts without touching the lid:
    //
    //   quickshell ipc call lid-sim simulate true
    //   quickshell ipc call lid-sim stop
    IpcHandler {
        target: "lid-sim"

        function simulate(closed: bool): void {
            root.simulatedClosed = closed;
        }

        function stop(): void {
            root.simulatedClosed = null;
        }
    }
}
