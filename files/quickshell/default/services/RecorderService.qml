pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// The island's own capture session: what it is recording, how, and with what
// armed. Distinct from CaptureService, which observes what *other* clients are
// capturing off the pipewire graph; this is the session the island itself
// starts and stops.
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
// Same reasoning as TogglesService, which was moved out of ActionsView
// earlier for the same reason: a keybind or script can now drive the same
// state as the button.
Singleton {
    id: root

    // Screen recording session
    property bool screenRecording: false

    // Which area the video record button targets: region, fullscreen, window
    property string videoMode: "region"

    // Whether the video recording captures the mic and the webcam
    property bool videoMic: false
    property bool videoCam: false

    // Countdown delays in seconds; 0 is off
    property int screenshotDelay: 0
    property int videoDelay: 0

    // Audio recording session
    property bool audioRecording: false
    property bool audioPaused: false

    // While a recording runs the island defaults to that recording's submenu
    // view, so the stop button stays reachable from wherever the user is.
    // Owning this here means the island's view follows the session rather
    // than a view mutating island state from a signal handler.
    onScreenRecordingChanged: {
        if (root.screenRecording)
            IslandService.setRecordingView("video");
        else
            IslandService.clearRecordingView("video");
    }

    onAudioRecordingChanged: {
        if (root.audioRecording)
            IslandService.setRecordingView("audio");
        else
            IslandService.clearRecordingView("audio");
    }

    IpcHandler {
        target: "recorder"

        function startScreen(): void { root.screenRecording = true; }
        function stopScreen(): void { root.screenRecording = false; }
        function toggleScreen(): void { root.screenRecording = !root.screenRecording; }

        function startAudio(): void { root.audioRecording = true; }
        function stopAudio(): void { root.audioRecording = false; }
        function toggleAudio(): void { root.audioRecording = !root.audioRecording; }
        function pauseAudio(on: bool): void { root.audioPaused = on; }

        // region | fullscreen | window
        function setVideoMode(mode: string): void { root.videoMode = mode; }

        function isRecording(): bool {
            return root.screenRecording || root.audioRecording;
        }
    }
}
