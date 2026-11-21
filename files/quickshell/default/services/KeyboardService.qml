pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root

    // Active keyboard layout name, e.g. "English (US)"; empty until the
    // first keyboard reports one
    property string layout: ""

    // Caps Lock / Num Lock state as last reported by hyprctl devices
    property bool capsLock: false
    property bool numLock: false

    // True once the first keyboard state has been read
    property bool ready: false

    // hyprctl devices has no event stream for keyboard state, so it is
    // polled like the storage / lid state; key presses are human-speed,
    // but a second keeps the shell simple
    Process {
        id: scan

        command: [
            "hyprctl",
            "devices",
        ]

        stdout: StdioCollector {
            onStreamFinished: root.parse(text)
        }
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        triggeredOnStart: true

        onTriggered: if (!scan.running)
            scan.running = true
    }

    function parse(text) {
        const lines = String(text || "").split("\n");
        let inKeyboard = false;

        for (let i = 0; i < lines.length; i++) {
            const line = lines[i];

            if (line.indexOf("Keyboard at") !== -1) {
                inKeyboard = true;
                continue;
            }

            if (line.length > 0 && line[0] !== "\t") {
                inKeyboard = false;
            }

            if (!inKeyboard)
                continue;

            if (line.indexOf("capsLock:") !== -1)
                root.capsLock = line.indexOf("capsLock: yes") !== -1;

            if (line.indexOf("numLock:") !== -1)
                root.numLock = line.indexOf("numLock: yes") !== -1;

            if (line.indexOf("active keymap:") !== -1) {
                const at = line.indexOf("active keymap:") + "active keymap:".length;
                root.layout = line.substring(at).trim();
            }
        }

        root.ready = true;
    }
}
