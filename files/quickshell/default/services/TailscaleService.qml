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

    // ---- whether this user may drive the daemon at all ---------------------
    //
    // The user this shell runs as, and the operator tailscaled will take orders
    // from ("" when none is recorded). `denied` is the comparison of the two.
    //
    // **Asked of the daemon rather than inferred from a refusal**, which is the
    // thing to keep if this is touched. It used to be latched from the
    // controller's stderr whenever that mentioned "operator" — and `tailscale
    // up` prints its entire usage on any flag error, which documents an
    // `--operator` flag. So a failure that had nothing to do with privilege
    // read as one, and the action went dim for the rest of the session saying
    // the operator was not set when it was.
    //
    // Reading it also makes the state *recover*. The old latch only cleared on
    // a toggle that succeeded, and a dim action has no toggle to offer — so
    // once it was wrong it stayed wrong. This answers again on a timer, so
    // `sudo tailscale set --operator=$USER` in a terminal lights the action
    // back up on its own.
    property string sessionUser: ""
    property string operatorUser: ""

    // Whether the operator has been read back at all. Until it has, nothing is
    // claimed: an unanswered question is not a refusal, and dimming the action
    // on startup before the first read would be exactly that.
    property bool operatorKnown: false

    readonly property bool denied: root.operatorKnown
        && root.sessionUser !== ""
        && root.operatorUser !== root.sessionUser

    // What the last refused up/down actually said, first line only, "" when the
    // last one was fine. Privilege is `denied` above; this is for everything
    // else that can go wrong, and exists so a refusal the operator check cannot
    // explain says *something* rather than being swallowed. It is deliberately
    // not wired into `ready`: a one-off failure should leave a button you can
    // press again, and only a cause that cannot work at all should take it away.
    property string lastError: ""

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
        root.lastError = "";
        root.backendState = on ? "Running" : "Stopped";

        // `up` with no flags, deliberately. tailscale treats any explicit flag
        // as the complete set of desired settings and refuses the command if an
        // unmentioned one would change — so passing, say, `--operator` here to
        // be helpful would turn a working toggle into an error about every other
        // pref. Bare `up` brings the tailnet online and touches nothing else.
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

        // Kept for the message, not for the verdict. Matching on substrings is
        // what went wrong before (see `denied`), so this only records the first
        // line for the tooltip — whether the user may write prefs at all is
        // read from the daemon, below.
        stderr: StdioCollector {
            onStreamFinished: {
                const message = String(text || "").trim();
                root.lastError = message === ""
                    ? "" : message.split("\n")[0];
            }
        }

        onExited: function(exitCode, exitStatus) {
            root.pending = false;

            if (exitCode === 0)
                root.lastError = "";

            // Let a poll say what actually happened rather than trusting the
            // optimistic write.
            if (!poll.running)
                poll.running = true;

            // And ask who the operator is again. A refusal is the one moment
            // the answer is worth having immediately rather than at the next
            // tick — it is what the tooltip is about to have to explain.
            if (exitCode !== 0 && !prefs.running)
                prefs.running = true;
        }
    }

    // Who we are. Once per session: a shell does not change user under itself.
    Process {
        id: whoami

        running: true
        command: ["id", "-un"]

        stdout: StdioCollector {
            onStreamFinished: root.sessionUser = String(text || "").trim()
        }
    }

    // Who tailscaled takes orders from. `debug prefs` is a read, and readable
    // by any local user — including one the daemon will not take a write from,
    // which is the whole point: this is how the dim action learns it may stop
    // being dim.
    Process {
        id: prefs

        command: ["tailscale", "debug", "prefs"]

        stdout: StdioCollector {
            onStreamFinished: {
                const payload = String(text || "").trim();

                if (payload === "")
                    return;

                let parsed = null;

                try {
                    parsed = JSON.parse(payload);
                } catch (error) {
                    // Same reasoning as the status poll: an answer we cannot
                    // read says nothing, so the last good one stands rather
                    // than being replaced by a guess.
                    return;
                }

                // Absent when no operator is recorded, which is a real answer
                // and not a missing one — nobody may write prefs without sudo.
                root.operatorUser = String(parsed.OperatorUser ?? "");
                root.operatorKnown = true;
            }
        }
    }

    Timer {
        // Slower than the status poll, because this is configuration rather
        // than state: the operator is set once by modules/tailscale.nix and
        // then only ever changed by hand. It is polled at all so that changing
        // it by hand is noticed without restarting the shell.
        interval: 30000
        running: true
        repeat: true
        triggeredOnStart: true

        onTriggered: if (!prefs.running) prefs.running = true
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
                sessionUser: root.sessionUser,
                operatorUser: root.operatorUser,
                lastError: root.lastError,
                hostname: root.hostname,
                peersOnline: root.peersOnline,
                exitNode: root.exitNode
            });
        }
    }
}
