pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import QtQuick

Singleton {
    id: root

    // Hardware output devices (sinks) and input devices (sources): pipewire
    // nodes that are not application streams, manage audio, and are not
    // loopback monitors of another device. Rebuilt whenever the node set
    // changes — a device pairing, connecting, or unplugging
    readonly property var outputs: devices(node => node.isSink)

    readonly property var inputs: devices(node => !node.isSink)

    // The current default output, for the expanded media card's device icon
    readonly property var defaultOutput: Pipewire.defaultAudioSink

    readonly property string defaultOutputDescription: {
        const node = root.defaultOutput;
        if (!node)
            return "";
        return node.description || node.nickname || node.name || "";
    }

    // Pipewire.nodes is a model: content changes do not retrigger bindings
    // through .values, so the device bindings read this tick — bumped on
    // every model change — to stay fresh, the same trick AlertStack uses
    // with its layoutTick
    property int nodesTick: 0

    function devices(match) {
        const tick = root.nodesTick; // keeps this fresh across set changes
        return Pipewire.nodes.values.filter(node =>
            !node.isStream
            && node.audio !== null
            && !(node.name ?? "").includes(".monitor")
            && match(node));
    }

    // Hint pipewire toward a device as the new default; the compositor of
    // sink/source preference may still keep another node when the
    // preferred one cannot be made default
    function setDefaultOutput(node) {
        Pipewire.preferredDefaultAudioSink = node;
    }

    function setDefaultInput(node) {
        Pipewire.preferredDefaultAudioSource = node;
    }

    Connections {
        target: Pipewire.nodes

        function onRowsInserted() { root.nodesTick++; }

        function onRowsRemoved() { root.nodesTick++; }
    }

    // Device-list IPC for poking at what the service sees:
    //
    //   quickshell ipc call audio-devices list
    IpcHandler {
        target: "audio-devices"

        function list(): string {
            const lines = ["outputs:"];
            for (const node of root.outputs)
                lines.push("  " + (node.description || node.name));
            lines.push("inputs:");
            for (const node of root.inputs)
                lines.push("  " + (node.description || node.name));
            return lines.join("\n");
        }
    }
}
