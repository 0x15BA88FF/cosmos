pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Sending a desktop notification, for the three things in the clock panel that
// must not be missed: a countdown reaching zero, a pomodoro phase changing and
// an alarm going off.
//
// The island's own alert is the primary signal and this is the second one. It
// exists because an alert lives for a few seconds in the corner of one screen:
// if the moment it appears is the moment you were looking at a document, the
// only thing left is a notification in the centre you can go back to.
//
// This shell *is* the notification daemon (NotificationService wraps the
// server), so a notification sent here comes straight back in and becomes a
// card in its own centre — which is exactly what is wanted, and it keeps
// working if another daemon ever replaces it.
//
// `notify-send` rather than a DBus call, because the server's interface takes
// eight arguments including two typed arrays and `dbus-send` spells that out in
// a way nobody can read. libnotify is in the shell's own packages
// (modules/quickshell.nix); if it is missing the island alert still fires, so a
// notification is an addition and never the only announcement.
Singleton {
    id: root

    readonly property bool available: ToolsService.has("notify-send")

    // `urgency` is "low", "normal" or "critical" — what the server reads to
    // decide whether a card can be held back by do-not-disturb. An alarm is
    // critical by that definition: it was set for this minute on purpose.
    function send(summary: string, body: string, urgency: string): void {
        if (!root.available)
            return;

        const args = [
            "notify-send",
            "--app-name=cosmos",
            "--urgency=" + (urgency !== "" ? urgency : "normal"),
            String(summary ?? "")
        ];

        const text = String(body ?? "");
        if (text !== "")
            args.push(text);

        Quickshell.execDetached(args);
    }

    IpcHandler {
        target: "notify"

        // quickshell ipc call notify send "Timer" "5 minutes is up"
        function send(summary: string, body: string): void {
            root.send(String(summary), String(body), "normal");
        }

        function state(): string {
            return JSON.stringify({ available: root.available });
        }
    }
}
