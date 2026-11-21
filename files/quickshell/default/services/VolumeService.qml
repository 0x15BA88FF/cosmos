pragma Singleton

import Quickshell
import Quickshell.Services.Pipewire
import QtQuick

Singleton {
    id: root

    // The default output the keybinds' wpctl commands act on; null until
    // pipewire finishes its initial sync, and briefly null across a
    // default-sink switch
    readonly property var sink: Pipewire.defaultAudioSink

    // The default input (microphone); same lifecycle as the sink
    readonly property var source: Pipewire.defaultAudioSource

    // sink/source .audio is only populated while the node is bound
    // (tracked below)
    readonly property bool sinkReady: sink !== null && sink.audio !== null

    readonly property bool sourceReady: source !== null && source.audio !== null

    // Average volume across the node's channels, 0..maxLevel. Nodes can
    // be driven past 100% (the keybinds cap wpctl at 1.5) and the OSD bar
    // treats maxLevel as full
    readonly property real maxLevel: 1.5

    readonly property real sinkVolume: root.sinkReady ? root.sink.audio.volume : 0

    readonly property bool sinkMuted: root.sinkReady ? root.sink.audio.muted : false

    readonly property real sourceVolume: root.sourceReady ? root.source.audio.volume : 0

    readonly property bool sourceMuted: root.sourceReady ? root.source.audio.muted : false

    // Binding the nodes is what makes volume / muted / channels live; the
    // tracker follows the defaults through device switches
    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink, Pipewire.defaultAudioSource]
    }

    function setVolume(level: real): void {
        if (!root.sinkReady)
            return;
        root.sink.audio.volume = Math.max(0, Math.min(root.maxLevel, level));
    }

    function toggleMuted(): void {
        if (!root.sinkReady)
            return;
        root.sink.audio.muted = !root.sinkMuted;
    }

    function setSourceVolume(level: real): void {
        if (!root.sourceReady)
            return;
        root.source.audio.volume = Math.max(0, Math.min(root.maxLevel, level));
    }

    function toggleSourceMuted(): void {
        if (!root.sourceReady)
            return;
        root.source.audio.muted = !root.sourceMuted;
    }
}
