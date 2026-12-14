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
    function screenshotGeometry(mode: string): string {
        if (mode === "region")
            return '-g "$(slurp)"';

        if (mode === "window")
            return '-g "$(hyprctl activewindow'
                + ' | awk \'/^[[:space:]]*at:/ { split($2, a, ",") }'
                + ' /^[[:space:]]*size:/ { split($2, s, ",") }'
                + ' END { printf "%d,%d %dx%d", a[1], a[2], s[1], s[2] }\')"';

        return "";
    }

    // region | fullscreen | window
    function takeScreenshot(mode: string): void {
        const delay = root.screenshotDelay > 0
            ? "sleep " + root.screenshotDelay + "; " : "";

        // The region picker has to come up *after* the countdown, or the delay
        // would be spent staring at a selection cursor rather than at whatever
        // is being waited for.
        CommandService.run(
            'mkdir -p "$HOME/Pictures"'
            + ' && f="$HOME/Pictures/screenshot-$(' + root.stamp + ').png"'
            + ' && ' + delay
            + 'grim ' + root.screenshotGeometry(mode) + ' "$f"'
            + ' && wl-copy < "$f"');
    }

    // ---- screen recording ------------------------------------------------

    // Fixed when the recording starts rather than bound, so changing the area
    // or the mic while one runs cannot restart the process underneath it.
    property var videoCommand: []

    function buildVideoCommand(): var {
        const delay = root.videoDelay > 0 ? "sleep " + root.videoDelay + "; " : "";
        const geometry = root.videoMode === "region" ? ' -g "$(slurp)"'
            : root.videoMode === "window" ? " " + root.screenshotGeometry("window")
            : "";

        // `exec` matters: it replaces the shell with wf-recorder, so the pid
        // this service holds is the recorder itself and the stop signal reaches
        // it rather than a shell that would never pass it on. The command
        // substitutions above run before the exec, so slurp still gets to ask
        // first.
        return ["sh", "-c",
            'mkdir -p "$HOME/Videos"'
            + ' && ' + delay
            + 'exec wf-recorder' + geometry
            + (root.videoMic ? " --audio" : "")
            + ' -f "$HOME/Videos/$(' + root.stamp + ').mp4"'];
    }

    function startVideo(): void {
        if (root.screenRecording)
            return;

        root.videoCommand = root.buildVideoCommand();
        root.screenRecording = true;
    }

    // SIGINT, not a terminate: wf-recorder finalises the container on an
    // interrupt, and a file that was killed instead is a file that may not
    // play. The watchdog is the backstop for a recorder that ignores it —
    // clearing the flag drops `running`, which terminates it the blunt way.
    function stopVideo(): void {
        if (!root.screenRecording)
            return;

        if (video.running) {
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

        // Covers every way a recording can end that the island did not ask
        // for: slurp cancelled with Escape, no wf-recorder installed, the
        // compositor refusing the capture. The session flag follows the
        // process, so the island stops showing a stop button for a recording
        // that is not running.
        onExited: function(exitCode, exitStatus) {
            videoWatchdog.stop();
            root.screenRecording = false;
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
            'mkdir -p "$HOME/Audio/recordings"'
            + ' && exec pw-record "$HOME/Audio/recordings/$(' + root.stamp + ').wav"'];

        root.audioPaused = false;
        root.audioRecording = true;
    }

    function stopAudio(): void {
        if (!root.audioRecording)
            return;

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

        onExited: function(exitCode, exitStatus) {
            audioWatchdog.stop();
            root.audioPaused = false;
            root.audioRecording = false;
        }
    }

    Timer {
        id: audioWatchdog

        interval: 2000
        repeat: false

        onTriggered: root.audioRecording = false
    }

    // ---- how a running session shows itself ------------------------------
    //
    // It used to take the island over: a recording parked the whole island on
    // its own submenu view, so the stop button was wherever you looked. That
    // view is gone with the rest of the actions view, and the session is
    // visible in two better places instead — the capture indicator in the
    // island's default view, which appears only while something is recording
    // and opens the panel on the tile that stops it, and the Screen recording
    // and Audio recording tiles themselves, which go red and say "Recording".
    //
    // Nothing is needed here for either: both read this service's own state.
    // Which is the point of the state living here rather than in a view
    // (DI-016) — the island following a session was the one thing in this file
    // that reached back out into the island's own navigation.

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
    }
}
