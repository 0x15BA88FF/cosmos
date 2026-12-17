pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// The island's own capture session: what it is recording, how, with what
// armed — and now the processes that actually do it. Distinct from
// CaptureService, which observes what *other* clients are capturing off the
// pipewire graph; this is the session the island itself starts and stops.
//
// This state used to live in ActionsView, with comments noting it belonged in
// a service. It had to move for two reasons:
//
//  - A running recording defaults the whole island to its submenu view, so a
//    *view* was driving global island state from a property handler. The
//    island's view should follow the session, not the other way round.
//  - A view can be unloaded. ActionsView survives today only because every
//    ViewSlot is permanently instantiated; the moment slots become unloadable,
//    a running recording would lose its state when the view went away.
//
// Same reasoning as TogglesService, which was moved out of ActionsView earlier
// for the same reason: a keybind or script can now drive the same state as the
// button.
//
// The commands live here rather than in ActionsCatalog because every one of
// them reads state this service owns — the armed delay, the chosen area,
// whether the mic is in. A catalogue entry that built its own command line
// would be reaching back in here for all of it.
Singleton {
    id: root

    // ---- session state ---------------------------------------------------

    // Screen recording session
    property bool screenRecording: false

    // Which area the video record button targets: region, fullscreen, window
    property string videoMode: "region"

    // And which area a screenshot takes, which until now was a choice made at
    // the moment of asking rather than a setting.
    //
    // It exists because the control centre's Tools page gives the screenshot a
    // *row*, and a row's body has to do something. The old header circle opened
    // the three modes instead, on the reasoning that there was no mode to
    // default to and inventing one would have the button and the catalogue
    // disagreeing about what a screenshot is — but the recording beside it has
    // had exactly this property since the beginning, and nobody wondered what
    // "record" meant. Region is the mode a person wants nine times in ten; the
    // group behind the row still takes any of the three *now*, and still sets
    // this.
    property string screenshotMode: "region"

    readonly property string screenshotModeName:
        root.modeName(root.screenshotMode)

    readonly property string videoModeName: root.modeName(root.videoMode)

    // One spelling of the three modes, for both. The panel printed its own copy
    // of this and so did a tooltip, which is two places for "fullscreen" to
    // become "Full screen".
    function modeName(mode: string): string {
        if (mode === "fullscreen")
            return "Fullscreen";
        if (mode === "window")
            return "Window";
        return "Region";
    }

    // Whether the video recording captures the mic and the webcam
    property bool videoMic: false
    property bool videoCam: false

    // Countdown delays in seconds; 0 is off
    property int screenshotDelay: 0
    property int videoDelay: 0

    // Audio recording session
    property bool audioRecording: false
    property bool audioPaused: false

    // Where captures land. Both follow the naming already in use in ~/Videos
    // (`2026-12-04_15-16-33.mp4`) and ~/Pictures (`screenshot-<stamp>.png`), so
    // the island's captures sort in with the ones already there rather than
    // starting a second convention beside them.
    readonly property string stamp: 'date +%Y-%m-%d_%H-%M-%S'

    // ---- how a capture reports back --------------------------------------
    //
    // Every capture here used to be fire-and-forget: the screenshot went out
    // through `CommandService.run`, which detaches, and the two recordings
    // cleared their session flag on *any* exit without looking at why. So a
    // shot that worked, a region abandoned with Escape, and a grim that is not
    // installed all looked identical from the outside — the island simply went
    // quiet and you went to the file manager to find out which had happened.
    //
    // So the processes are watched, and they say which. Three outcomes, because
    // three is what a capture actually has:
    //
    //   saved      it is on disk, and `lastPath` says where
    //   cancelled  you called it off — Escape out of slurp. Not a failure, and
    //              deliberately distinct from one: a cancel wants a quiet
    //              acknowledgement, an error wants to be read
    //   failed     it did not happen, and `lastDetail` says what the tool said
    //
    // The signal is what the alert card listens to. State *and* a signal because
    // they answer different questions: the card needs to know an outcome just
    // arrived (a second identical screenshot is still worth confirming, which a
    // property change alone would not say), and it needs the fields to draw.
    property string lastKind: ""
    property string lastOutcome: ""
    property string lastPath: ""
    property string lastDetail: ""

    signal captureFinished(string kind, string outcome, string path, string detail)

    function report(kind: string, outcome: string, path: string, detail: string): void {
        root.lastKind = kind;
        root.lastOutcome = outcome;
        root.lastPath = path;
        root.lastDetail = detail;

        root.captureFinished(kind, outcome, path, detail);
    }

    // The exit code a capture script uses to say "you cancelled this", picked
    // out of the range no tool in these pipelines returns on its own. Without
    // it a cancelled region is indistinguishable from a broken one: slurp exits
    // non-zero either way, and so does the grim that gets handed no geometry.
    readonly property int cancelCode: 10

    // The clipboard is the other half of a screenshot (see takeScreenshot), so
    // a copy that failed is worth saying — but the file is still there, so it
    // is a note on a success rather than a failure of its own.
    readonly property int clipboardCode: 13

    // The first line of whatever the tool complained about, which is the part
    // that names the problem; the rest is usage. Empty when it said nothing.
    function firstLine(text: string): string {
        const message = String(text ?? "").trim();
        return message === "" ? "" : message.split("\n")[0];
    }

    // ---- screenshots -----------------------------------------------------

    // grim takes the picture, slurp picks the region, and wl-copy puts it on
    // the clipboard as well as on disk — a screenshot that is only a file is
    // half a screenshot.
    //
    // `window` asks Hyprland where the focused window is. `hyprctl -j` would be
    // the obvious way to read that, but there is no jq on this machine, so the
    // plain output is parsed instead: its `at:` and `size:` lines are two
    // whitespace-separated fields each. POSIX character classes rather than
    // `\s`, which only gawk understands.
    // The geometry, into shell variable `g`, and `exit cancelCode` if the user
    // called it off.
    //
    // It used to substitute straight into grim's argument — `-g "$(slurp)"` —
    // which threw away the one thing worth knowing: slurp's exit status. A
    // cancelled selection became an empty `-g ""`, and grim then failed with a
    // geometry complaint, so "I pressed Escape" arrived looking like "grim is
    // broken". Taking the substitution on its own line is what lets the two be
    // told apart.
    function screenshotGeometry(mode: string): string {
        if (mode === "region")
            return 'g="$(slurp)" || exit ' + root.cancelCode + '\n';

        if (mode === "window")
            return 'g="$(hyprctl activewindow'
                + ' | awk \'/^[[:space:]]*at:/ { split($2, a, ",") }'
                + ' /^[[:space:]]*size:/ { split($2, s, ",") }'
                + ' END { printf "%d,%d %dx%d", a[1], a[2], s[1], s[2] }\')"\n';

        return "";
    }

    // Whether a shot is in flight — the countdown, the region picker, grim
    // itself. One at a time: slurp has the pointer while it is asking, so a
    // second shot started over the top of it could not be aimed anyway.
    readonly property bool screenshotBusy: shot.running

    property var screenshotCommand: []

    // region | fullscreen | window
    function takeScreenshot(mode: string): void {
        if (shot.running)
            return;

        const delay = root.screenshotDelay > 0
            ? "sleep " + root.screenshotDelay + "\n" : "";

        // The region picker has to come up *after* the countdown, or the delay
        // would be spent staring at a selection cursor rather than at whatever
        // is being waited for.
        //
        // The path is printed on stdout at the end rather than worked out again
        // on this side: the name carries a timestamp taken *in the script*, so
        // recomputing it here would name a different file whenever a second
        // ticked over between the two — and the alert would point at a
        // screenshot that does not exist.
        root.screenshotCommand = ["sh", "-c",
            'mkdir -p "$HOME/Pictures" || exit 1\n'
            + 'f="$HOME/Pictures/screenshot-$(' + root.stamp + ').png"\n'
            + delay
            + root.screenshotGeometry(mode)
            + 'grim ' + (mode === "fullscreen" ? "" : '-g "$g" ') + '"$f" || exit 1\n'
            + 'wl-copy < "$f" || exit ' + root.clipboardCode + '\n'
            + 'printf %s "$f"\n'];

        shot.running = true;
    }

    Process {
        id: shot

        command: root.screenshotCommand

        stdout: StdioCollector {}
        stderr: StdioCollector {}

        onExited: function(exitCode, exitStatus) {
            const path = String(shot.stdout.text || "").trim();
            const detail = root.firstLine(shot.stderr.text);

            if (exitCode === root.cancelCode) {
                root.report("screenshot", "cancelled", "", "");
                return;
            }

            // Saved, but only half of it: the file is on disk and the clipboard
            // did not take it. Worth saying, because the next thing you do is
            // probably a paste.
            if (exitCode === root.clipboardCode) {
                root.report("screenshot", "saved", path,
                    "Clipboard unavailable");
                return;
            }

            if (exitCode !== 0) {
                root.report("screenshot", "failed", "",
                    detail !== "" ? detail : "grim exited " + exitCode);
                return;
            }

            root.report("screenshot", "saved", path, "");
        }
    }

    // ---- captures whose whole product is the clipboard ---------------------
    //
    // OCR and the colour picker. The *commands* stay with the catalogue, which
    // is where they belong — neither reads any state this service owns, which
    // is the test for living in this file (see the note at the top). What comes
    // back here is the watching, so there is one path that reports an outcome
    // rather than a second one growing beside it.
    //
    // These are the captures that most needed it: a screenshot at least leaves
    // a file you can go and look at, whereas "the text is on the clipboard" and
    // "slurp was cancelled" are indistinguishable until the next paste.
    property string clipKind: ""
    property var clipCommand: []

    readonly property bool clipBusy: clip.running

    function runClip(kind: string, script: string): void {
        if (clip.running)
            return;

        root.clipKind = kind;
        root.clipCommand = ["sh", "-c", script];

        clip.running = true;
    }

    Process {
        id: clip

        command: root.clipCommand

        stderr: StdioCollector {}

        onExited: function(exitCode, exitStatus) {
            const detail = root.firstLine(clip.stderr.text);

            if (exitCode === root.cancelCode) {
                root.report(root.clipKind, "cancelled", "", "");
                return;
            }

            if (exitCode !== 0) {
                root.report(root.clipKind, "failed", "",
                    detail !== "" ? detail : "exited " + exitCode);
                return;
            }

            // No path: the clipboard is the destination, and the card says so
            // rather than pointing at a temp file the pipeline has deleted.
            root.report(root.clipKind, "copied", "", "");
        }
    }

    // ---- screen recording ------------------------------------------------

    // Fixed when the recording starts rather than bound, so changing the area
    // or the mic while one runs cannot restart the process underneath it.
    property var videoCommand: []

    function buildVideoCommand(): var {
        const delay = root.videoDelay > 0 ? "sleep " + root.videoDelay + "\n" : "";
        const geometry = root.screenshotGeometry(root.videoMode);

        // `exec` matters: it replaces the shell with wf-recorder, so the pid
        // this service holds is the recorder itself and the stop signal reaches
        // it rather than a shell that would never pass it on. The command
        // substitutions above run before the exec, so slurp still gets to ask
        // first — and `exit cancelCode` inside the geometry line is why Escape
        // out of that picker is reported as a cancel rather than as a recorder
        // that would not start.
        //
        // The path goes out on stdout *before* the exec, which is the only
        // moment there is to print it: after it, this shell is wf-recorder.
        return ["sh", "-c",
            'mkdir -p "$HOME/Videos" || exit 1\n'
            + 'f="$HOME/Videos/$(' + root.stamp + ').mp4"\n'
            + delay
            + geometry
            + 'printf \'%s\\n\' "$f"\n'
            + 'exec wf-recorder'
            + (geometry === "" ? "" : ' -g "$g"')
            + (root.videoMic ? " --audio" : "")
            + ' -f "$f"'];
    }

    // Where this recording is going, and the last thing the recorder
    // complained about.
    //
    // Read line by line rather than collected, which matters here and not for
    // the screenshot: a recording runs for as long as you leave it running, and
    // a StdioCollector holds the entire stream in memory until the process
    // ends. An hour of wf-recorder chatter is an hour of accumulation for the
    // sake of one line printed at the start. SplitParser keeps the line it
    // needs and lets the rest go.
    property string videoPath: ""
    property string videoError: ""

    function startVideo(): void {
        if (root.screenRecording)
            return;

        root.videoPath = "";
        root.videoError = "";
        root.videoCommand = root.buildVideoCommand();
        root.screenRecording = true;
    }

    // Whether the island asked for the stop, which is the only way to tell a
    // finished recording from a broken one. wf-recorder is killed by the signal
    // that ends it, so its exit status says "died of SIGINT" for both the
    // recording you stopped and the one that fell over — the difference is
    // whether we were the ones who asked, and nothing in the process can know
    // that.
    property bool videoStopping: false

    // SIGINT, not a terminate: wf-recorder finalises the container on an
    // interrupt, and a file that was killed instead is a file that may not
    // play. The watchdog is the backstop for a recorder that ignores it —
    // clearing the flag drops `running`, which terminates it the blunt way.
    function stopVideo(): void {
        if (!root.screenRecording)
            return;

        if (video.running) {
            root.videoStopping = true;
            video.signal(2);
            videoWatchdog.restart();
        } else {
            root.screenRecording = false;
        }
    }

    function toggleVideo(): void {
        if (root.screenRecording)
            root.stopVideo();
        else
            root.startVideo();
    }

    Process {
        id: video

        running: root.screenRecording
        command: root.videoCommand

        // The first line is the path printed before the exec; anything after it
        // is wf-recorder's own chatter, which is read and dropped.
        stdout: SplitParser {
            splitMarker: "\n"

            onRead: line => {
                if (root.videoPath === "")
                    root.videoPath = String(line).trim();
            }
        }

        // The *last* complaint, not the first: when a recorder dies part-way
        // the line that says why is the one at the end.
        stderr: SplitParser {
            splitMarker: "\n"

            onRead: line => {
                const message = String(line).trim();
                if (message !== "")
                    root.videoError = message;
            }
        }

        // Covers every way a recording can end that the island did not ask
        // for: slurp cancelled with Escape, no wf-recorder installed, the
        // compositor refusing the capture. The session flag follows the
        // process, so the island stops showing a stop button for a recording
        // that is not running.
        onExited: function(exitCode, exitStatus) {
            videoWatchdog.stop();
            root.screenRecording = false;

            const asked = root.videoStopping;
            root.videoStopping = false;

            const path = root.videoPath;
            const detail = root.videoError;

            if (exitCode === root.cancelCode) {
                root.report("video", "cancelled", "", "");
                return;
            }

            // Asked for, so the file is finalised and this is a success
            // whatever SIGINT did to the exit status.
            if (asked) {
                root.report("video", "saved", path, "");
                return;
            }

            // Nobody asked and it is gone: it never started, or it fell over
            // part-way. Either way there is nothing to point at.
            root.report("video", "failed", "",
                detail !== "" ? detail : "wf-recorder exited " + exitCode);
        }
    }

    Timer {
        id: videoWatchdog

        interval: 2000
        repeat: false

        onTriggered: root.screenRecording = false
    }

    // ---- audio recording -------------------------------------------------

    property var audioCommand: []

    function startAudio(): void {
        if (root.audioRecording)
            return;

        root.audioCommand = ["sh", "-c",
            'mkdir -p "$HOME/Audio/recordings" || exit 1\n'
            + 'f="$HOME/Audio/recordings/$(' + root.stamp + ').wav"\n'
            + 'printf \'%s\\n\' "$f"\n'
            + 'exec pw-record "$f"'];

        root.audioPath = "";
        root.audioError = "";
        root.audioPaused = false;
        root.audioRecording = true;
    }

    // As videoPath and videoError, and read the same way for the same reason.
    property string audioPath: ""
    property string audioError: ""

    // As videoStopping, and for the same reason: pw-record dies of the signal
    // that ends it either way.
    property bool audioStopping: false

    function stopAudio(): void {
        if (!root.audioRecording)
            return;

        root.audioStopping = true;

        // A paused capture is a stopped process; it has to be let go before it
        // can act on an interrupt.
        if (root.audioPaused)
            audio.signal(18);

        root.audioPaused = false;

        if (audio.running) {
            audio.signal(2);
            audioWatchdog.restart();
        } else {
            root.audioRecording = false;
        }
    }

    // Pause stalls the capture rather than recording silence: SIGSTOP holds
    // pw-record where it is, SIGCONT lets it carry on, and the WAV simply has
    // the paused stretch missing instead of flat. The honest caveat is that
    // pipewire may drop a client that has been stalled a long time — if it
    // does, the process exits and the handler below ends the session rather
    // than leaving the island showing a recording nothing is writing.
    function setAudioPaused(on: bool): void {
        if (!root.audioRecording || root.audioPaused === on)
            return;

        audio.signal(on ? 19 : 18);
        root.audioPaused = on;
    }

    function toggleAudioPaused(): void {
        root.setAudioPaused(!root.audioPaused);
    }

    Process {
        id: audio

        running: root.audioRecording
        command: root.audioCommand

        stdout: SplitParser {
            splitMarker: "\n"

            onRead: line => {
                if (root.audioPath === "")
                    root.audioPath = String(line).trim();
            }
        }

        stderr: SplitParser {
            splitMarker: "\n"

            onRead: line => {
                const message = String(line).trim();
                if (message !== "")
                    root.audioError = message;
            }
        }

        onExited: function(exitCode, exitStatus) {
            audioWatchdog.stop();
            root.audioPaused = false;
            root.audioRecording = false;

            const asked = root.audioStopping;
            root.audioStopping = false;

            const path = root.audioPath;
            const detail = root.audioError;

            if (asked) {
                root.report("audio", "saved", path, "");
                return;
            }

            // pipewire dropping a long-stalled client lands here too (see
            // setAudioPaused), which is the honest caveat that note describes —
            // and this is where it stops being invisible.
            root.report("audio", "failed", "",
                detail !== "" ? detail : "pw-record exited " + exitCode);
        }
    }

    Timer {
        id: audioWatchdog

        interval: 2000
        repeat: false

        onTriggered: root.audioRecording = false
    }

    // ---- how long it has been running ------------------------------------
    //
    // Timestamps, not counters. The elapsed time is worked out from the wall
    // clock whenever something asks for it, so a late tick, a missed one, or a
    // second hand that was not running at all cannot make it drift — the same
    // arithmetic TimerService does for a countdown, and for the same reason.
    //
    // Written from handlers on the session flags rather than from start() and
    // stop(), because a recording ends several ways the island never asked
    // for: the process exiting on its own, slurp cancelled with Escape,
    // wf-recorder missing, the watchdog above. Every one of those lands on the
    // flag, so the flag is the one place that cannot be gone around.
    property double screenStartedAt: 0
    property double audioStartedAt: 0

    // Audio can be paused, and the file does not grow while it is — SIGSTOP
    // holds pw-record where it stands (see setAudioPaused), so the paused
    // stretch is missing from the WAV rather than silent in it. The elapsed
    // time has to match the file: this is the milliseconds spent paused so
    // far, and the instant the current pause began, 0 while it is running.
    property double audioPausedTotal: 0
    property double audioPausedAt: 0

    onScreenRecordingChanged:
        root.screenStartedAt = root.screenRecording ? Date.now() : 0

    onAudioRecordingChanged: {
        root.audioStartedAt = root.audioRecording ? Date.now() : 0;
        root.audioPausedTotal = 0;
        root.audioPausedAt = 0;
    }

    onAudioPausedChanged: {
        if (root.audioPaused) {
            root.audioPausedAt = Date.now();
            return;
        }

        if (root.audioPausedAt > 0) {
            root.audioPausedTotal += Date.now() - root.audioPausedAt;
            root.audioPausedAt = 0;
        }
    }

    // Whether anything is being captured at all, in one property, because
    // three places ask: the island's cycle (which view sits at its home
    // position), the recording view itself, and the second hand below.
    readonly property bool recording: root.screenRecording || root.audioRecording

    // The second hand, asked for only while something is recording and handed
    // back the moment nothing is. The shell's 1s pulse does not run when
    // nothing needs it (ClockService.wantSeconds), and an elapsed readout is
    // exactly the kind of thing that needs it — one of the two counters in the
    // shell that is counting *up*.
    onRecordingChanged: {
        if (root.recording)
            ClockService.wantSeconds();
        else
            ClockService.dropSeconds();
    }

    // Milliseconds so far. Reading `ClockService.second` is what makes these
    // re-evaluate once a second; the value itself comes from the wall clock.
    readonly property int screenElapsed: {
        if (!root.screenRecording)
            return 0;

        const tick = ClockService.second;
        return Math.max(0, Date.now() - root.screenStartedAt);
    }

    readonly property int audioElapsed: {
        if (!root.audioRecording)
            return 0;

        const tick = ClockService.second;
        const paused = root.audioPausedTotal
            + (root.audioPaused && root.audioPausedAt > 0
                ? Date.now() - root.audioPausedAt : 0);

        return Math.max(0, Date.now() - root.audioStartedAt - paused);
    }

    // mm:ss, and h:mm:ss once there is an hour to show. Minutes are padded
    // even under ten, unlike MediaService's track position: this is a counter
    // being watched out of the corner of an eye, and a readout that changes
    // width as it passes 10:00 draws that eye for the wrong reason.
    function elapsedLabel(ms: int): string {
        const total = Math.max(0, Math.floor(ms / 1000));
        const seconds = total % 60;
        const minutes = Math.floor(total / 60) % 60;
        const hours = Math.floor(total / 3600);

        const body = root.pad2(minutes) + ":" + root.pad2(seconds);
        return hours > 0 ? hours + ":" + body : body;
    }

    function pad2(value: int): string {
        return value < 10 ? "0" + value : "" + value;
    }

    // ---- how a running session shows itself ------------------------------
    //
    // It used to take the island over: a recording parked the whole island on
    // its own submenu view, so the stop button was wherever you looked. That
    // was wrong in a way worth keeping written down — it took the island away
    // from whatever you had it on, from *any* view, for as long as the capture
    // ran.
    //
    // What there is now is narrower on purpose. The island's home position —
    // cell 0 of the cycle — holds the recording view instead of the default
    // row while this service is recording (IslandService.views), and the other
    // two cycle views are one scroll away exactly as they always were. So the
    // session is unmissable where the island rests, and it commandeers
    // nothing. The Screen recording and Audio recording tiles in the control
    // centre's Tools page are the other place it shows, and the view points at
    // them: everything that *stops* a capture lives there.
    //
    // Nothing is needed here for any of it: all of them read this service's
    // own state. Which is the point of the state living here rather than in a
    // view (DI-016) — the island following a session was the one thing in this
    // file that reached back out into the island's own navigation, and it
    // still does not.

    IpcHandler {
        target: "recorder"

        function startScreen(): void { root.startVideo(); }
        function stopScreen(): void { root.stopVideo(); }
        function toggleScreen(): void { root.toggleVideo(); }

        function startAudio(): void { root.startAudio(); }
        function stopAudio(): void { root.stopAudio(); }

        function toggleAudio(): void {
            if (root.audioRecording)
                root.stopAudio();
            else
                root.startAudio();
        }

        function pauseAudio(on: bool): void { root.setAudioPaused(on); }

        // region | fullscreen | window
        function setVideoMode(mode: string): void { root.videoMode = mode; }
        function setScreenshotMode(mode: string): void { root.screenshotMode = mode; }

        // quickshell ipc call recorder screenshot region
        function screenshot(mode: string): void {
            const value = String(mode).toLowerCase();
            root.takeScreenshot(value === "fullscreen" || value === "window"
                ? value : "region");
        }

        // The shot the control centre's Tools row takes: whichever mode is set,
        // rather than one named at the call site
        function shoot(): void { root.takeScreenshot(root.screenshotMode); }

        function isRecording(): bool {
            return root.screenRecording || root.audioRecording;
        }

        // What the last capture did, for a script that wants to chain off it
        function lastResult(): string {
            return JSON.stringify({
                kind: root.lastKind,
                outcome: root.lastOutcome,
                path: root.lastPath,
                detail: root.lastDetail
            });
        }
    }
}
