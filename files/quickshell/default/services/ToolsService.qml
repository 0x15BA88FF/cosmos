pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Which optional command-line tools this machine actually has.
//
// Several actions are a one-line call to a program that may or may not be
// installed: a screenshot needs grim and slurp, the colour picker needs
// hyprpicker, a screen recording needs wf-recorder, the night-light toggle
// needs hyprsunset. The alternative to asking is a button that looks exactly
// like a working one and silently does nothing — which is what the island's
// placeholder actions already looked like, and the thing worth not rebuilding.
//
// So the catalogue gates those actions on `ToolsService.has(...)` and the row
// draws them dim (`IslandAction.ready`). An action that cannot run says so
// before it is clicked.
//
// One probe, at startup, in one subprocess. The paths behind these names are
// stable across a rebuild (/etc/profiles/per-user/<user>/bin), so their
// *contents* changing is exactly the case a re-probe has to catch — hence
// `refresh()`, and the fact that any config hot-reload re-runs the probe for
// free.
Singleton {
    id: root

    // The tools worth asking about: every program the catalogue gates on, and
    // `wn`, which the launcher's dictionary mode gates on for the same
    // reason. Adding an action or a mode that shells out means adding its
    // program here.
    readonly property var watched: [
        "grim",
        "slurp",
        "hyprpicker",
        "wf-recorder",
        "hyprsunset",
        "pw-record",
        "systemd-inhibit",
        "tailscale",
        "tesseract",
        // WordNet, for the launcher's dictionary mode. Not an action's
        // program — the one entry here that a *mode* asks about — because
        // "no entry for dog" and "wn is not installed" are the same empty
        // list otherwise, and the second one is not about the word.
        "wn"
    ]

    // Names found on PATH. Empty until the first probe finishes, which is why
    // `probed` exists: "not installed" and "not asked yet" must not look the
    // same to a button that dims on the answer.
    property var present: ({})

    property bool probed: false

    function has(tool: string): bool {
        // Before the first answer arrives, assume the tool is there. A button
        // that starts dim and lights up a moment later draws the eye to the one
        // thing that has not changed; assuming present means the only visible
        // correction is the rarer one.
        if (!root.probed)
            return true;

        return root.present[tool] === true;
    }

    function refresh(): void {
        if (!probe.running)
            probe.running = true;
    }

    // `command -v` per name in one shell, printing the ones that resolve.
    // Looping in the shell rather than running one process per tool keeps this
    // to a single fork at startup.
    Process {
        id: probe

        running: true

        command: [
            "sh",
            "-c",
            'for tool in "$@"; do command -v "$tool" >/dev/null 2>&1 && echo "$tool"; done',
            "sh"
        ].concat(root.watched)

        stdout: StdioCollector {
            onStreamFinished: {
                const found = {};

                for (const line of String(text || "").split("\n")) {
                    const name = line.trim();
                    if (name !== "")
                        found[name] = true;
                }

                root.present = found;
                root.probed = true;
            }
        }
    }

    IpcHandler {
        target: "tools"

        // quickshell ipc call tools refresh — after a rebuild installs
        // something the shell has already decided is missing.
        function refresh(): void { root.refresh(); }

        function state(): string {
            return JSON.stringify({
                probed: root.probed,
                present: root.watched.filter(tool => root.present[tool] === true),
                missing: root.watched.filter(tool => root.present[tool] !== true)
            });
        }
    }
}
