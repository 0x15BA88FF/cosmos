pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Audio spectrum for the expanded media card. Cava runs in raw ASCII mode
// and writes one frame per line; the values are sampled down to the number
// of bars the card draws. It only runs while the card is open and audio is
// actually playing, so an idle shell never pays for a visualiser nobody sees.
Singleton {
    id: root

    // Bars the card draws. Cava computes more internally so the sampled
    // values still cover the whole spectrum.
    readonly property int barCount: 9

    // Normalized 0..1 values, one per drawn bar, refreshed every frame
    property var values: root.zeros()

    property int frames: 0
    property string lastLine: ""

    // Path to the mirrored cava config next to this module
    readonly property string configPath: Quickshell.shellPath("config/cava.conf")

    readonly property bool active: IslandService.shown
        && IslandService.mediaExpanded
        && MediaService.playing

    function zeros() {
        const out = [];
        for (let i = 0; i < root.barCount; i++)
            out.push(0);
        return out;
    }

    // Cava ascii frames are bar values separated by ';', with a trailing
    // delimiter before the newline. Drop empties, then sample evenly across
    // the spectrum so nine bars still see low, mid and high frequencies.
    function ingest(line) {
        root.frames++;
        if (root.frames < 4) {
            root.lastLine = String(line);
            console.log("cava frame:", line);
        }

        const parts = String(line).split(";").filter(value => value.trim() !== "");
        if (parts.length < 2)
            return;

        const out = [];
        for (let i = 0; i < root.barCount; i++) {
            const at = Math.min(parts.length - 1,
                Math.floor(i * parts.length / root.barCount));
            const value = Number(parts[at]) || 0;
            out.push(Math.max(0, Math.min(1, value / 1000)));
        }

        root.values = out;
    }

    onActiveChanged: {
        if (!root.active)
            root.values = root.zeros();
    }

    Process {
        id: cava

        running: root.active
        command: ["cava", "-p", root.configPath]

        stdout: SplitParser {
            splitMarker: "\n"
            onRead: line => root.ingest(line)
        }

        stderr: SplitParser {
            splitMarker: "\n"
            onRead: line => console.warn("cava stderr:", line)
        }
    }
}
