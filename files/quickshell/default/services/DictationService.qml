pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick

import "../config"

// Speech to text, as it looks to the user: a glow where the cursor is and a
// card beside it filling with words, which you click to drop the transcript
// into whatever has focus.
//
// **This is a demo.** No recogniser is wired in. `start()` plays a scripted
// sentence back at a speaking cadence and synthesises the levels the aura
// pulses to, so the whole surface — the aura, the card, the per-word reveal,
// the paste — can be looked at and tuned before there is anything to listen
// to. Everything a real backend would have to provide is already named and
// in one place:
//
//   transcript / partial / words   what has been heard
//   level / bars                   how loud it is, overall and per band
//   phase                          where the session is
//
// Swapping the demo out means calling `hypothesise()` and `commit()` from a
// recogniser instead of from the script timer below, and replacing the
// synthesis block with real input levels. The overlay reads only the
// properties above and has no idea which is feeding it.
//
// Why the levels are synthesised rather than taken from the mic: cava can do
// it (CavaService already parses its ASCII frames) but it names its input
// device in a config file, so a mic-reactive build needs a generated config
// per session and a device that exists. Against a scripted sentence it would
// also be *wrong* — the bars would move while the demo was silent and sit
// still while words appeared. Synthesised from the script, the pulse and the
// words are the same event, which is what it will look like once it is real.
Singleton {
    id: root

    // ---- phases -----------------------------------------------------------
    //
    // Spelled out as constants because three different files compare against
    // them and a typo in a string comparison is silent.
    readonly property string phaseIdle: "idle"
    readonly property string phaseListening: "listening"
    readonly property string phaseReady: "ready"
    readonly property string phaseSent: "sent"

    // Copied rather than typed. A separate phase, not a flag on `sent`,
    // because the card says which happened and "Pasted" after a right click
    // would be a lie about where the text went.
    readonly property string phaseCopied: "copied"

    property string phase: root.phaseIdle

    // The overlay is mapped for every phase but idle — `sent` included, since
    // that is the confirmation tick and it needs a frame to be seen in.
    readonly property bool active: root.phase !== root.phaseIdle

    // The two phases that mean "done, and here is the confirmation"
    readonly property bool finished: root.phase === root.phaseSent
        || root.phase === root.phaseCopied
    readonly property bool listening: root.phase === root.phaseListening

    // ---- what has been heard ----------------------------------------------

    // Words that have landed. An array rather than a string because the card
    // reveals them one at a time, and a Repeater over words is the only way
    // to give each its own entry animation.
    property var words: []

    // The word currently being heard: shown dim and ahead of the committed
    // ones, the way every dictation UI shows an unstable hypothesis. Becomes
    // a committed word a beat later.
    property string partial: ""

    // The whole thing, for `paste()` and for anything that wants one string
    readonly property string transcript: root.words.join(" ")

    // Non-empty transcript, i.e. there is something worth pasting
    readonly property bool hasText: root.words.length > 0

    // ---- levels -----------------------------------------------------------

    // Overall loudness, 0..1. The aura's bloom radius and the ripples' opacity
    // both come off this.
    property real level: 0

    // Per-band levels, 0..1, low frequency first. The radial wave around the
    // cursor and the strip in the card draw one bar each.
    readonly property int barCount: 32
    property var bars: root.zeros()

    // ---- where the cursor is ----------------------------------------------
    //
    // In Hyprland's global layout coordinates. The overlay subtracts its own
    // monitor's origin to get window coordinates.
    property int cursorX: 0
    property int cursorY: 0

    // False until the first reading lands. Until then the overlay puts the
    // aura in the middle of the screen rather than in the top-left corner,
    // which is what (0, 0) would look like.
    property bool cursorKnown: false

    // Whatever the cursor poll wrote to stderr, read back through the `state`
    // IPC. Only arrives when the loop exits, i.e. when the session ends.
    property string cursorError: ""

    // ---- paste ------------------------------------------------------------
    //
    // Same arrangement as EmojiService.type(): a Process, not execDetached, so
    // a wtype that could not reach the focused window says so somewhere. See
    // the comment there — the reasoning is identical and is not repeated.
    property int lastPasteExit: -1
    property string lastPasteError: ""

    // ---- tunables ---------------------------------------------------------
    //
    // Local, not in Config. Config holds what the shell agrees on — colours,
    // the durations views share, the frame. These are one feature's internals
    // (how fast a synthesised envelope decays, how long a tick is shown) and
    // nothing outside this file has an opinion about them. The colours and the
    // animation durations the overlay uses *do* come from Config.

    // How often the cursor is read while a session is up, in milliseconds.
    // 20Hz: the aura interpolates between readings (see the overlay's Behavior
    // on its position) so this does not have to be frame rate, and each
    // reading is an `hyprctl` exec.
    readonly property int cursorInterval: 50

    // Frame interval for the synthesised levels. Separate from the cursor
    // poll because this one is cheap and wants to be smooth.
    readonly property int levelInterval: 16

    // How long the confirmation tick stays up after a paste
    readonly property int sentDuration: 900

    function zeros(): var {
        const out = [];
        for (let i = 0; i < root.barCount; i++)
            out.push(0);
        return out;
    }

    // ---- the session ------------------------------------------------------

    // Start listening. Idempotent: the keybind is a toggle and the control
    // centre tile is the same action, so this gets called on an already-open
    // session often enough to matter.
    function start(): void {
        if (root.phase === root.phaseListening)
            return;

        root.words = [];
        root.partial = "";
        root.level = 0;
        root.bars = root.zeros();
        root.lastPasteExit = -1;
        root.lastPasteError = "";

        script.index = 0;

        // Setting the phase is what starts everything else: the cursor poll and
        // the level synthesis are both bound to it, and the overlay maps itself
        // off `active`. Nothing here starts them by hand.
        root.phase = root.phaseListening;

        script.restart();
    }

    // Stop listening and keep whatever landed. The card stays up on `ready`
    // waiting to be clicked — stopping is not discarding, which is the whole
    // point of the surface.
    function stop(): void {
        if (!root.listening)
            return;

        script.stop();
        settle.restart();

        // An unstable word at the moment you stop is still a word you said
        if (root.partial !== "")
            root.commit(root.partial);

        root.partial = "";
        root.phase = root.phaseReady;
    }

    function toggle(): void {
        if (root.listening)
            root.stop();
        else
            root.start();
    }

    // Put the overlay away without pasting
    function dismiss(): void {
        script.stop();
        settle.stop();
        root.phase = root.phaseIdle;
        root.partial = "";
        root.level = 0;
        root.bars = root.zeros();
    }

    // ---- feeding the transcript -------------------------------------------
    //
    // The seam. A real recogniser calls these two and nothing else.

    // An unstable hypothesis: what it thinks is being said right now
    function hypothesise(text: string): void {
        root.partial = String(text ?? "");
    }

    // A word (or phrase) the recogniser is sure of
    function commit(text: string): void {
        const value = String(text ?? "").trim();
        if (value === "")
            return;

        // Reassigned rather than pushed: a push mutates the array in place and
        // QML's change signal never fires, so the card would not redraw. Same
        // trap CavaService's `values` avoids by building a new array.
        root.words = root.words.concat([value]);
    }

    // ---- pasting ----------------------------------------------------------

    function paste(): void {
        if (!root.hasText || typist.running)
            return;

        root.lastPasteExit = -1;
        root.lastPasteError = "";

        // `--` so a transcript starting with a dash is text and not a flag,
        // and `-s` so wtype waits for focus to settle before it types. The
        // overlay never takes the keyboard (the window asks for no focus at
        // all) so there is no handover to wait for here the way the launcher
        // has one — but the click itself can still land before the compositor
        // has finished telling the focused window about it, and the wait costs
        // nothing against a transcript going into the wrong window.
        typist.command = ["wtype", "-s", String(Config.typeFocusDelay),
                          "--", root.transcript];
        typist.running = true;

        root.phase = root.phaseSent;
        sent.restart();
    }

    // Second action: the transcript on the clipboard instead of in the window.
    // Through wl-copy, as ClipboardService does, rather than Qt's clipboard.
    function copy(): void {
        if (!root.hasText)
            return;

        Quickshell.execDetached(["wl-copy", "--", root.transcript]);

        root.phase = root.phaseCopied;
        sent.restart();
    }

    // ---- the demo script --------------------------------------------------
    //
    // One entry per word. `gap` is the pause *before* that word, which is what
    // makes it read as speech rather than a typewriter: the gaps after a comma
    // and before the second clause are longer, and the run of short words in
    // the middle comes out in a rush.
    //
    // The sentence is deliberately long enough to wrap to three lines, so the
    // card's growth and the per-word reveal are both visible in one session.
    readonly property var demoScript: [
        { word: "Let's",      gap: 420 },
        { word: "ship",       gap: 150 },
        { word: "the",        gap: 110 },
        { word: "dictation",  gap: 130 },
        { word: "overlay",    gap: 180 },
        { word: "this",       gap: 320 },
        { word: "week —",     gap: 140 },
        { word: "it",         gap: 520 },
        { word: "listens",    gap: 160 },
        { word: "right",      gap: 140 },
        { word: "where",      gap: 120 },
        { word: "the",        gap: 110 },
        { word: "cursor",     gap: 130 },
        { word: "is,",        gap: 190 },
        { word: "and",        gap: 480 },
        { word: "one",        gap: 170 },
        { word: "click",      gap: 150 },
        { word: "drops",      gap: 200 },
        { word: "it",         gap: 130 },
        { word: "into",       gap: 120 },
        { word: "whatever",   gap: 160 },
        { word: "has",        gap: 130 },
        { word: "focus.",     gap: 180 }
    ];

    // Drives the script. Non-repeating and restarted with the next gap each
    // time, which is how the cadence varies — a repeating timer would have one
    // interval for the whole sentence.
    Timer {
        id: script

        property int index: 0

        // Set per step; the first is overwritten before it is used
        interval: 300
        repeat: false

        onTriggered: {
            const steps = root.demoScript;
            if (script.index >= steps.length) {
                // The sentence is finished. A real session would keep
                // listening; the demo stops, because a demo that never ends
                // never shows the thing you click.
                root.stop();
                return;
            }

            const step = steps[script.index];

            // Commit what was unstable, then show the next word as unstable.
            // One step behind by design: there is always exactly one dim word
            // ahead of the committed ones while listening.
            if (root.partial !== "")
                root.commit(root.partial);

            root.hypothesise(step.word);

            // Each word is a burst of energy the aura pulses on. Longer words
            // carry more of it, and the envelope decays over the gap that
            // follows, so the glow breathes with the sentence.
            levels.energy = Math.min(1, 0.55 + step.word.length * 0.055);

            script.index++;
            script.interval = steps[Math.min(script.index, steps.length - 1)].gap;
            script.restart();
        }
    }

    // After `stop()` the levels fall rather than cutting to zero, so the aura
    // settles instead of snapping shut while the card is still up waiting to
    // be clicked.
    //
    // A decay, not a delay. This was a one-shot timer that zeroed everything
    // after 600ms, which is not a fall at all: the bars held their last frame
    // for six tenths of a second and then vanished between one frame and the
    // next. Ramping them down on the same interval the synthesis runs at is
    // the same few lines and is actually what it claimed to be.
    Timer {
        id: settle

        interval: root.levelInterval
        repeat: true

        onTriggered: {
            const out = [];
            for (let i = 0; i < root.barCount; i++)
                out.push((root.bars[i] || 0) * 0.9);

            root.bars = out;
            root.level *= 0.9;

            if (root.level < 0.01) {
                root.level = 0;
                root.bars = root.zeros();
                settle.stop();
            }
        }
    }

    // Holds the confirmation tick, then puts the overlay away
    Timer {
        id: sent

        interval: root.sentDuration
        repeat: false
        onTriggered: root.dismiss()
    }

    // ---- synthesised levels -----------------------------------------------
    //
    // Replace this whole block with a real input level source and nothing else
    // in the shell has to change.
    //
    // The shape is what makes it read as a voice rather than as noise: energy
    // arrives per word (above) and decays, each band wobbles at its own rate
    // so the bars never move as one, and the band envelope is weighted towards
    // the low-mid range because that is where speech lives. Every value is
    // then eased towards its target rather than jumped to, which is the
    // difference between a waveform and a flicker.
    Timer {
        id: levels

        // Energy the current word put in, decaying towards zero
        property real energy: 0

        // Free-running phase, so the wobble does not restart with each session
        property real clock: 0

        interval: root.levelInterval
        repeat: true
        running: root.listening

        onTriggered: {
            levels.clock += 0.016;

            // Words land every 110–520ms and the envelope has to still be
            // falling when the next one arrives, or each word would read as an
            // isolated blip
            levels.energy *= 0.94;

            const out = [];
            let sum = 0;

            for (let i = 0; i < root.barCount; i++) {
                // 0 at both ends of the spectrum, 1 around the first third —
                // a voice, not a full-range mix
                const place = i / (root.barCount - 1);
                const envelope = Math.pow(Math.sin(Math.PI * Math.pow(place, 0.62)), 1.6);

                // Each band on its own wobble. The multipliers are coprime
                // enough that the pattern does not visibly repeat.
                const wobble =
                    0.62 + 0.26 * Math.sin(levels.clock * (7.3 + i * 0.91) + i * 1.7)
                         + 0.12 * Math.sin(levels.clock * (19.1 + i * 0.37) + i * 0.4);

                const target = Math.max(0, Math.min(1,
                    levels.energy * envelope * wobble));

                // Asymmetric smoothing: snap up, fall off slowly. A symmetric
                // filter makes every bar look like it is underwater.
                const previous = root.bars[i] || 0;
                const eased = target > previous
                    ? previous + (target - previous) * 0.55
                    : previous + (target - previous) * 0.18;

                out.push(eased);
                sum += eased;
            }

            root.bars = out;

            // Overall level is the mean, lifted a little so a quiet moment
            // still shows a core rather than going dark
            root.level = Math.min(1, (sum / root.barCount) * 2.1);
        }
    }

    // ---- the cursor -------------------------------------------------------
    //
    // Hyprland has no push for pointer motion and Quickshell 0.3 exposes no
    // cursor position, so this polls. One shell loop rather than one Process
    // per reading, and only while a session is up — an idle shell runs nothing.
    //
    // The cost is an `hyprctl` exec every `cursorInterval`. That is the price
    // of the aura following the cursor at all today; when a cursor position
    // lands in Quickshell or Hyprland grows an event for it, this is the only
    // thing that has to change.
    Process {
        id: cursorPoll

        running: root.active
        command: ["sh", "-c",
                  "while :; do hyprctl cursorpos; sleep "
                  + (root.cursorInterval / 1000) + "; done"]

        stdout: SplitParser {
            splitMarker: "\n"
            onRead: line => root.readCursor(line)
        }

        // Collected rather than left to the log. The loop runs for as long as
        // the session does, so a compositor with no `hyprctl` on PATH would
        // otherwise write "not found" to the shell log twenty times a second
        // for the whole session. A collector holds it until the process exits
        // instead, and the `state` IPC is where to look for it.
        stderr: StdioCollector {
            onStreamFinished: root.cursorError = String(text || "").trim()
        }
    }

    // `hyprctl cursorpos` prints "1234, 567". Anything else — the error text
    // it prints when there is no compositor to ask — leaves the last known
    // position alone rather than putting the aura at (0, 0).
    function readCursor(line: string): void {
        const parts = String(line).split(",");
        if (parts.length !== 2)
            return;

        const x = Number(parts[0].trim());
        const y = Number(parts[1].trim());
        if (!isFinite(x) || !isFinite(y))
            return;

        root.cursorX = Math.round(x);
        root.cursorY = Math.round(y);
        root.cursorKnown = true;
    }

    Process {
        id: typist

        stderr: StdioCollector {
            onStreamFinished: root.lastPasteError = String(text || "").trim()
        }

        // Both parameters declared even though only the first is read, as
        // EmojiService does: naming only `exitCode` leaves exitStatus's type
        // unresolved and qmllint says so
        onExited: function (exitCode, exitStatus) {
            root.lastPasteExit = exitCode;
        }
    }

    // ---- IPC --------------------------------------------------------------
    //
    // `qs ipc call dictation ...`. The keybind goes through the actions
    // catalog like everything else; this is for driving the demo by hand —
    // which is most of what a demo is for — and for reading back what the
    // paste did, since by the time wtype runs the card is gone and there is
    // nowhere to show an error.
    IpcHandler {
        target: "dictation"

        function start(): void { root.start(); }
        function stop(): void { root.stop(); }
        function toggle(): void { root.toggle(); }
        function dismiss(): void { root.dismiss(); }
        function paste(): void { root.paste(); }
        function copy(): void { root.copy(); }

        // Put the aura somewhere without a mouse, for demoing over a
        // screen recording or in a nested session that has no pointer
        function at(x: int, y: int): void {
            root.cursorX = x;
            root.cursorY = y;
            root.cursorKnown = true;
        }

        function state(): string {
            return JSON.stringify({
                phase: root.phase,
                words: root.words.length,
                transcript: root.transcript,
                partial: root.partial,
                level: Math.round(root.level * 100) / 100,
                cursor: [root.cursorX, root.cursorY],
                cursorKnown: root.cursorKnown,
                cursorError: root.cursorError,
                pasteExit: root.lastPasteExit,
                pasteError: root.lastPasteError
            }, null, 2);
        }
    }
}
