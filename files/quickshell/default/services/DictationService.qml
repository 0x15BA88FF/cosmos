pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick

import "../config"

// Speech to text: a glow where the cursor is and a card beside it filling
// with words, which you click to drop the transcript into whatever has focus.
//
// **whisper.cpp does the listening now.** `whisper-stream` runs for as long as
// a session does, capturing the default input and printing a block of text per
// utterance; this parses those blocks into words and the overlay draws them.
// The model is pinned and linked by modules/quickshell.nix — see
// Config.whisperModel.
//
// Voice-activity mode (`--step 0`) rather than the sliding window, and that
// choice is the parser. With a step size whisper-stream re-prints the whole
// window every chunk over `\33[2K\r`, so the output is a terminal animation
// and reading it means undoing one. In VAD mode it waits for you to stop
// talking and emits a delimited block:
//
//     ### Transcription 3 START | t0 = 0 ms | t1 = 2900 ms
//     this is what you said
//     ### Transcription 3 END
//
// which is a format, not a redraw. The cost is that words land per utterance
// rather than per word, so the card fills in phrases. That is also closer to
// what the text will be: whisper revises freely inside an utterance and
// anything shown sooner would be shown wrong.
//
// What a demo still exists for: `ipc call dictation demo` plays a scripted
// sentence at a speaking cadence with no microphone involved, which is how the
// surface gets looked at and tuned without talking to it.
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

    // ---- the engine -------------------------------------------------------

    // Whisper has loaded the model and is listening. It prints
    // "[Start speaking]" once it is ready, and that can take a few seconds on
    // the medium model, so the card says nothing until it is true.
    property bool engineReady: false

    // Whatever whisper-stream wrote to stderr, read back through `state`.
    // This is where "no such model" and "no capture device" arrive.
    property string engineError: ""

    // Scripted sentence instead of a microphone. Off unless `demo` asked.
    property bool demoMode: false

    // Something went wrong and here is the sentence for it, shown on the card
    // where the words would be.
    //
    // The card has no room for a status line any more and should not grow
    // one — but a session that opens, listens to nothing and closes again
    // with no explanation is the worst thing this feature can do, and before
    // the first rebuild that is exactly what happens: `whisper-stream` is not
    // on PATH yet. An error is text, the card shows text, so it goes there.
    property string notice: ""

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

    // Set by the overlay once it starts receiving pointer motion of its own.
    // From then on it knows better than this service does where the cursor is,
    // and the `hyprctl` poll below stops — it only exists to place the aura
    // for the first frame, before any motion has happened.
    property bool pointerLive: false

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
        root.engineReady = false;
        root.engineError = "";
        root.notice = "";
        root.chunk = "";
        root.inChunk = false;
        root.pointerLive = false;
        root.levelsLive = false;
        root.levelsError = "";
        root.emptyBlocks = 0;

        // Setting the phase is what starts everything else: the cursor poll,
        // the level synthesis and whisper-stream itself are all bound to it,
        // and the overlay maps itself off `active`. Nothing here starts them
        // by hand.
        root.phase = root.phaseListening;

        if (root.demoMode) {
            script.restart();
        } else {
            whisper.running = true;
            startup.restart();

            // The meter is independent of the engine: if cava will not run,
            // dictation still works and the aura falls back to breathing.
            root.writeCavaConfig();
            cava.running = true;
        }
    }

    // Stop listening and keep whatever landed. The card stays up on `ready`
    // waiting to be clicked — stopping is not discarding, which is the whole
    // point of the surface.
    function stop(): void {
        if (!root.listening)
            return;

        script.stop();
        startup.stop();
        whisper.running = false;
        cava.running = false;
        settle.restart();

        // Whatever whisper had mid-utterance is lost — it only emits on a
        // completed block — so the unstable text is committed here rather
        // than thrown away with the process.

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
        startup.stop();
        settle.stop();
        whisper.running = false;
        cava.running = false;
        root.demoMode = false;
        root.notice = "";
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

    // ---- levels, from the microphone --------------------------------------
    //
    // The aura used to pulse on a synthesised envelope, because the demo had
    // no audio to measure. With whisper running there is a microphone open,
    // and the aura should follow *that* — it did not, and an aura that does
    // not move while you are talking is the feature failing in the one place
    // the user is looking.
    //
    // Whisper cannot provide it: its VAD says whether someone is speaking,
    // never how loudly, and in voice-activity mode it says even that only
    // once the utterance is over. So this is a second reader of the same
    // source — cava, which the media card already uses, in its raw ASCII
    // mode. Two captures of one device is fine on PipeWire.
    //
    // cava names its input in a config file rather than on the command line,
    // and the device is whatever is default right now, so the config is
    // generated per session instead of living in the repo beside cava.conf.

    // The PipeWire node name of the current default input. cava's own
    // `source = auto` is no use here: it means the monitor of the default
    // *sink*, which is the speakers, not the microphone.
    readonly property string micSource: AudioDevicesService.defaultInput
        ? AudioDevicesService.defaultInput.name : ""

    readonly property string cavaConfigPath:
        (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp")
            + "/cosmos-dictation-cava.conf"

    // True once a frame has actually arrived. Until then — and if cava never
    // runs at all — the synthesised envelope keeps the aura alive rather than
    // leaving it dead on screen.
    property bool levelsLive: false

    property string levelsError: ""

    FileView {
        id: cavaConfig

        path: root.cavaConfigPath
        atomicWrites: true
    }

    function writeCavaConfig(): void {
        cavaConfig.setText(
            "# Generated per dictation session by DictationService.\n"
            + "# The source is the default input at the moment it was written.\n"
            + "[general]\n"
            + "bars = " + root.barCount + "\n"
            + "framerate = 60\n"
            + "autosens = 1\n"
            + "lower_cutoff_freq = 50\n"
            + "higher_cutoff_freq = 8000\n"
            + "sleep_timer = 0\n"
            + "\n[input]\n"
            + "method = pipewire\n"
            + "source = " + (root.micSource === "" ? "auto" : root.micSource) + "\n"
            + "\n[output]\n"
            + "method = raw\n"
            + "raw_target = /dev/stdout\n"
            + "data_format = ascii\n"
            + "ascii_max_range = 1000\n"
            + "bar_delimiter = 59\n"
            + "frame_delimiter = 10\n"
            + "channels = mono\n"
            + "mono_option = average\n"
            + "\n[smoothing]\n"
            // Lower than the media card's 65: this is a voice meter, and it
            // should twitch on a syllable rather than glide.
            + "noise_reduction = 30\n");
    }

    Process {
        id: cava

        command: ["cava", "-p", root.cavaConfigPath]

        stdout: SplitParser {
            splitMarker: "\n"
            onRead: line => root.ingestLevels(line)
        }

        stderr: StdioCollector {
            onStreamFinished: root.levelsError = String(text || "").trim()
        }
    }

    // One cava frame: bar values separated by ';', with a trailing delimiter.
    // Same shape CavaService parses, and the bar count is already ours so
    // there is nothing to resample.
    function ingestLevels(line: string): void {
        const parts = String(line).split(";").filter(v => v.trim() !== "");
        if (parts.length < 2)
            return;

        const out = [];
        let sum = 0;

        for (let i = 0; i < root.barCount; i++) {
            const at = Math.min(parts.length - 1,
                Math.floor(i * parts.length / root.barCount));
            const v = Math.max(0, Math.min(1, (Number(parts[at]) || 0) / 1000));
            out.push(v);
            sum += v;
        }

        root.bars = out;
        root.level = Math.min(1, (sum / root.barCount) * 1.6);
        root.levelsLive = true;
    }

    // ---- whisper ----------------------------------------------------------

    // Accumulates the lines of one "### Transcription N" block
    property string chunk: ""
    property bool inChunk: false

    // `running` is set by hand rather than bound to the phase.
    //
    // A binding looks tidier and breaks on the first failure: when a process
    // cannot start, Quickshell writes `running = false` itself, which
    // overwrites the binding — so the session after a failed one would never
    // start the engine again, with nothing in the code to say why.
    Process {
        id: whisper

        // **The capture device, which is the whole reason this worked on
        // nothing.**
        //
        // whisper-stream captures through SDL, and SDL left to itself picks
        // its ALSA backend and opens ALSA's idea of the default device.
        // Measured here: under that backend it enumerates two raw devices
        // ("Stereo Microphone", "Digital Microphone") and opens whichever
        // ALSA calls default — which on this machine is not the source
        // anything else records from. Under the pulse backend it enumerates
        // the PipeWire graph instead, EasyEffects and all.
        //
        // So the backend is pinned to pulse and the source is pinned to the
        // same node cava is reading. Whatever the default input is, whisper,
        // the level meter and the recorder are now all listening to it, and
        // a session cannot end up transcribing a device the user is not
        // talking into.
        //
        // The symptom when this was wrong is worth recognising: VAD fires on
        // room noise, whisper returns "[inaudible]" or "[BLANK_AUDIO]", the
        // artefact is stripped as the artefact it is, and the card shows
        // nothing at all — identical to the engine not running.
        environment: {
            // PULSE_SOURCE only when there is a name to put in it: an empty
            // one is not "use the default", it is a source called "".
            const env = { SDL_AUDIODRIVER: "pulseaudio" };
            if (root.micSource !== "")
                env.PULSE_SOURCE = root.micSource;
            return env;
        }

        // `--step 0` selects voice-activity mode, which is what makes the
        // output parseable (see the note at the top of this file). `--length`
        // is how much audio one utterance may be; `-vth` is how loud it has to
        // be to count as speech at all.
        command: [
            "whisper-stream",
            "-m", Config.whisperModel,
            "-t", String(Config.whisperThreads),
            "--step", "0",
            "--length", String(Config.whisperUtteranceMs),
            "-vth", String(Config.whisperVadThreshold),
            "-l", "en"
        ]

        stdout: SplitParser {
            splitMarker: "\n"
            onRead: line => root.ingest(line)
        }

        // Collected rather than left to the log: a missing model or a missing
        // capture device is a sentence of stderr the user needs, and the card
        // is the wrong place to put it. `ipc call dictation state` is where to
        // look.
        stderr: StdioCollector {
            onStreamFinished: root.engineError = String(text || "").trim()
        }

        onExited: function (exitCode, exitStatus) {
            if (!root.listening || root.demoMode)
                return;

            // The engine dying mid-session is not something to hide. If it
            // had already started listening, keep what it heard and end the
            // session; if it never got that far, it failed to run at all and
            // the reason is worth a sentence on the card.
            if (!root.engineReady)
                root.notice = root.engineError !== ""
                    ? root.engineError
                    : "whisper-stream would not start. Is whisper-cpp "
                        + "installed? It arrives with a rebuild.";

            root.stop();
        }
    }

    // One line of whisper-stream's output.
    function ingest(line: string): void {
        const text = String(line);

        // Matched without its brackets on purpose. whisper prints
        // "[Start speaking]", and the brackets are decoration that costs
        // nothing to stop depending on.
        if (text.indexOf("Start speaking") !== -1) {
            root.engineReady = true;
            return;
        }

        if (text.indexOf("### Transcription") === 0) {
            if (text.indexOf("START") !== -1) {
                root.chunk = "";
                root.inChunk = true;
            } else {
                root.flush();
                root.inChunk = false;
            }
            return;
        }

        if (!root.inChunk)
            return;

        const piece = text.trim();
        if (piece === "")
            return;

        root.chunk += (root.chunk === "" ? "" : " ") + piece;

        // Show the block as it is read, dim, and replace it with committed
        // words when it ends. Within one block this is the hypothesis.
        root.partial = root.clean(root.chunk);

        // Each line that arrives is speech happening, which is all the aura
        // gets to know about loudness — see the level block below.
        levels.energy = 1;
    }

    // How many blocks in a row cleaned down to nothing. Whisper emits
    // "[inaudible]" and "[BLANK_AUDIO]" when it hears something it cannot
    // make out, and stripping those is right — but doing it silently makes a
    // session that is mis-hearing look exactly like one that is not running
    // at all, which is where an evening went.
    property int emptyBlocks: 0

    // Commit the finished block, word by word so the card can reveal them.
    function flush(): void {
        const text = root.clean(root.chunk);
        const raw = root.chunk;
        root.chunk = "";
        root.partial = "";

        if (text === "") {
            root.emptyBlocks++;

            // Only once nothing at all has landed. Mid-transcript, the
            // occasional unintelligible block is just a cough.
            if (root.words.length === 0 && root.emptyBlocks >= 2)
                root.notice = "Hearing audio but no words — whisper returns "
                    + raw.trim() + ". Check the input device.";

            return;
        }

        root.emptyBlocks = 0;
        root.notice = "";

        const parts = text.split(/\s+/).filter(w => w !== "");
        if (parts.length === 0)
            return;

        root.words = root.words.concat(parts);
    }

    // Whisper annotates what it could not transcribe, and those annotations
    // are not words anyone said. `[BLANK_AUDIO]`, `(wind blowing)`,
    // `[ Silence ]` and friends are bracketed, which is the one thing they
    // reliably have in common.
    function clean(text: string): string {
        return String(text ?? "")
            .replace(/\[[^\]]*\]/g, " ")
            .replace(/\([^)]*\)/g, " ")
            .replace(/\*[^*]*\*/g, " ")
            .replace(/\s+/g, " ")
            .trim();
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

    // Nothing from the engine for this long and it is not coming.
    //
    // Loading the medium model takes seconds, not milliseconds, so this
    // cannot be short — but a process that fails to *exec* may never exit
    // either, and without this the overlay would sit open listening to
    // nothing for as long as the user left it there.
    Timer {
        id: startup

        interval: Config.whisperStartupTimeout
        repeat: false

        onTriggered: {
            if (!root.listening || root.demoMode || root.engineReady)
                return;

            root.notice = root.engineError !== ""
                ? root.engineError
                : "whisper did not start listening. Check the model at "
                    + Config.whisperModel;
            root.stop();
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

        // Only while nothing real is arriving: the demo has no microphone,
        // and a session whose cava failed to start should still have an aura
        // that moves rather than one that looks broken.
        running: root.listening && !root.levelsLive

        onTriggered: {
            levels.clock += 0.016;

            // The envelope has to still be falling when the next burst
            // arrives, or every word would read as an isolated blip.
            levels.energy *= 0.94;

            // A floor while a session is up, so the aura breathes between
            // utterances instead of going out and relighting.
            //
            // This is the honest limit of what the aura knows. Whisper's VAD
            // tells us *that* someone is speaking, never how loudly — the
            // energy above is pumped once per line of transcription, which is
            // speech happening rather than speech measured. True level
            // metering needs a second capture of the same source (cava can do
            // it; CavaService already parses its frames) and a generated
            // config naming the device. Not wired, and the aura does not
            // pretend otherwise: it breathes, and it swells when words land.
            if (root.listening)
                levels.energy = Math.max(levels.energy, 0.18);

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
    // Where to put the aura on the *first* frame, and nothing more.
    //
    // This used to run for the whole session at 20Hz, because the overlay had
    // no other way to know where the pointer was. It does now: the window
    // covers the screen and takes pointer input, so it is told about every
    // motion event directly (see the HoverHandler in DictationOverlay). The
    // poll stops the moment that takes over — which is the first time the
    // pointer moves — so a session that starts and stays still costs a few
    // `hyprctl` reads and a session that does not costs almost none.
    //
    // It cannot be dropped entirely: before any motion has happened there has
    // been no event to learn the position from, and an aura that waited for
    // the user to jiggle the mouse would open in the middle of the screen.
    Process {
        id: cursorPoll

        running: root.active && !root.pointerLive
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

        // The scripted sentence, with no microphone involved. For looking at
        // the surface without talking to it.
        function demo(): void {
            root.dismiss();
            root.demoMode = true;
            root.start();
        }

        function stop(): void { root.stop(); }
        function toggle(): void { root.toggle(); }
        function dismiss(): void { root.dismiss(); }
        function paste(): void { root.paste(); }
        function copy(): void { root.copy(); }

        // One line of whisper-stream output, as if the engine had printed it.
        // The parser is the part of this service most likely to be wrong and
        // the part hardest to reach — it needs a microphone, a model and
        // someone talking. This reaches it with none of them.
        //
        // One caveat when using it, and it is the IPC's, not the parser's: an
        // argument that *starts* with "[" arrives with its brackets stripped,
        // so `feed "[BLANK_AUDIO]"` is received as "BLANK_AUDIO" and looks
        // exactly like a parser that fails to drop artefacts. Measured; a
        // bracket anywhere but the first character survives. Real lines come
        // off the process's stdout through SplitParser and never touch this.
        function feed(line: string): void { root.ingest(String(line)); }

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
                engineReady: root.engineReady,
                engineError: root.engineError,
                notice: root.notice,
                micSource: root.micSource,
                levelsLive: root.levelsLive,
                levelsError: root.levelsError,
                emptyBlocks: root.emptyBlocks,
                demoMode: root.demoMode,
                words: root.words.length,
                transcript: root.transcript,
                partial: root.partial,
                level: Math.round(root.level * 100) / 100,
                cursor: [root.cursorX, root.cursorY],
                cursorKnown: root.cursorKnown,
                cursorError: root.cursorError,
                pointerLive: root.pointerLive,
                pasteExit: root.lastPasteExit,
                pasteError: root.lastPasteError
            }, null, 2);
        }
    }
}
