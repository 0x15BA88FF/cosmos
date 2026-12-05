pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Whether this machine is on its tailnet, and the one button that changes it.
//
// Shaped like KanataService, and for the same reasons: the state belongs to a
// system daemon rather than to the shell, the daemon can be driven from a
// terminal or a keybind just as easily as from the island, and so the state is
// *polled* rather than owned. An optimistic write plus a `pending` gate keeps a
// stale reading from overwriting the click that is still in flight.
//
// `tailscale status` is readable by any local user, but `up` and `down` are
// not: tailscaled checks the caller against the operator recorded in its prefs.
// modules/tailscale.nix sets that operator, so the toggle works without a
// password — and when it has not been set (or nobody has logged in to the
// tailnet yet) `denied` and `needsLogin` say so, and the catalogue draws the
// action dim instead of offering a button that cannot work.
Singleton {
    id: root

    // Backend state as tailscaled reports it: Running, Stopped, NeedsLogin,
    // NoState, Starting. Empty before the first answer.
    property string backendState: ""

    // On the tailnet and routing.
    readonly property bool connected: root.backendState === "Running"

    // The daemon answered at all. False means tailscaled is not running, the
    // CLI is missing, or the socket is not readable — all of which mean the
    // toggle has nothing to talk to.
    property bool available: false

    // The tailnet has no credentials for this machine. `tailscale up` would
    // start an interactive browser login and print a URL into a subprocess
    // nobody is watching, so the action stays dim and says this instead.
    readonly property bool needsLogin:
        root.backendState === "NeedsLogin" || root.backendState === "NoState"

    // The last up/down was refused for lack of privilege — the operator is not
    // set, so this is a configuration problem rather than a transient one and
    // it stays latched until a toggle succeeds.
    property bool denied: false

    // This machine's name on the tailnet, and how many peers are online.
    // Tooltip detail: a toggle that says "connected" and nothing else cannot be
    // told apart from one that is lying.
    property string hostname: ""
    property int peersOnline: 0

    // Name of the exit node in use, "" when traffic is not being routed
    // through one.
    property string exitNode: ""

    // A toggle is in flight; the poller stays quiet so the reading it is
    // waiting for cannot be overwritten by the one before it.
    property bool pending: false

    readonly property string stateName: {
        if (!root.available)
            return "unavailable";
        if (root.needsLogin)
            return "not logged in";
        return root.connected ? "connected" : "disconnected";
    }

    function toggle(): void {
        root.setConnected(!root.connected);
    }

    function setConnected(on: bool): void {
        if (root.pending || !root.available || root.needsLogin)
            return;

        root.pending = true;
        root.backendState = on ? "Running" : "Stopped";

        controller.command = ["tailscale", on ? "up" : "down"];
        controller.running = true;
    }

    Process {
        id: poll

        command: ["tailscale", "status", "--json"]

        stdout: StdioCollector {
            onStreamFinished: {
                if (root.pending)
                    return;

                const payload = String(text || "").trim();

                if (payload === "") {
                    root.available = false;
                    return;
                }

                let status = null;

                try {
                    status = JSON.parse(payload);
                } catch (error) {
                    // A half-written or unparseable answer says nothing about
                    // the tailnet; leave the last good reading in place rather
                    // than reporting a disconnect that did not happen.
                    return;
                }

                root.available = true;
                root.backendState = String(status.BackendState ?? "");

                // Trailing dot: DNSName is a FQDN, and the trailing root label
                // is correct there but reads as a typo in a tooltip.
                const name = String(status.Self?.DNSName ?? "");
                root.hostname = name.endsWith(".") ? name.slice(0, -1) : name;

                const peers = status.Peer ?? {};
                let online = 0;

                for (const key in peers)
                    if (peers[key].Online === true)
                        online++;

                root.peersOnline = online;

                // The exit node is a peer flagged as the one in use; its
                // DNSName is the readable half of the record.
                let exit = "";

                for (const key in peers) {
                    const peer = peers[key];

                    if (peer.ExitNode === true) {
                        const peerName = String(peer.DNSName ?? "");
                        exit = peerName.endsWith(".")
                            ? peerName.slice(0, -1) : peerName;
                        break;
                    }
                }

                root.exitNode = exit;
            }
        }

        // Status failing is itself an answer: the daemon is not reachable.
        onExited: function(exitCode, exitStatus) {
            if (exitCode !== 0 && !root.pending) {
                root.available = false;
                root.backendState = "";
            }
        }
    }

    Process {
        id: controller

        stderr: StdioCollector {
            onStreamFinished: {
                const message = String(text || "").toLowerCase();

                // tailscaled refuses an unprivileged caller with "access
                // denied"; anything else that went wrong is not a privilege
                // problem and must not latch the action off.
                if (message.includes("access denied")
                        || message.includes("operator")
                        || message.includes("permission denied"))
                    root.denied = true;
            }
        }

        onExited: function(exitCode, exitStatus) {
            root.pending = false;

            if (exitCode === 0)
                root.denied = false;

            // Let a poll say what actually happened rather than trusting the
            // optimistic write.
            if (!poll.running)
                poll.running = true;
        }
    }

    Timer {
        // Slower than kanata's second: this forks a CLI that talks to a daemon
        // over a socket, and tailnet state changes on the scale of a network
        // coming and going rather than a keypress.
        interval: 5000
        running: true
        repeat: true
        triggeredOnStart: true

        onTriggered: if (!poll.running && !root.pending)
            poll.running = true
    }

    IpcHandler {
        target: "tailscale"

        // quickshell ipc call tailscale toggle
        function toggle(): void { root.toggle(); }
        function up(): void { root.setConnected(true); }
        function down(): void { root.setConnected(false); }
        function isConnected(): bool { return root.connected; }

        function state(): string {
            return JSON.stringify({
                backendState: root.backendState,
                available: root.available,
                needsLogin: root.needsLogin,
                denied: root.denied,
                hostname: root.hostname,
                peersOnline: root.peersOnline,
                exitNode: root.exitNode
            });
        }
    }
}
