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

    readonly property string defaultOutputDescription:
        root.deviceName(root.defaultOutput)

    // The current default input, so the mic slider's device list can tick it
    readonly property var defaultInput: Pipewire.defaultAudioSource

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

    // A device's display name, in the order of how much it tells the user
    // apart from its neighbours. `description` is the long form wireplumber
    // builds ("500 Series Chipset Family ... Speaker"), `nickname` the short
    // one ("Speaker"); the long form is what distinguishes two cards of the
    // same model, so it wins.
    function deviceName(node): string {
        if (!node)
            return "";

        return String(node.description || node.nickname || node.name || "");
    }

    // Which glyph stands for a device.
    //
    // Pipewire does not publish a single "what kind of thing is this" field,
    // so this reads the hints it does publish, most specific first. The
    // properties map carries them when wireplumber copied the device's own
    // onto the node (`device.form_factor`, `device.bus`, `device.icon_name`,
    // `device.api`); where it did not, the node's name and description carry
    // the same information in prose — measured on this hardware, the ALSA
    // sinks publish no form factor at all and are told apart only by
    // "HDMI / DisplayPort 3 Output" versus "Speaker". So both are consulted
    // and the answer falls back to a generic speaker or microphone rather
    // than to nothing.
    //
    // Order is by specificity, not by preference: a USB headset is a headset
    // before it is a USB device, and a Bluetooth headset is a headset before
    // it is a Bluetooth device — otherwise the bus would label every
    // peripheral plugged into it the same way.
    function deviceIcon(node): string {
        const sink = node ? node.isSink === true : true;
        const generic = sink ? "volume-2" : "mic";

        if (!node)
            return generic;

        const props = node.properties ?? ({});
        const hint = [
            props["device.form_factor"],
            props["device.icon_name"],
            props["device.bus"],
            props["device.api"],
            node.nickname,
            node.description,
            node.name
        ].map(value => String(value ?? "").toLowerCase()).join(" ");

        if (/headphone|headset|hands-free|handsfree|earbud|earphone/.test(hint))
            return "headphones";

        if (/hdmi|displayport|display-port|\bdisplay\b|\btv\b|video-display/.test(hint))
            return "monitor";

        if (/\busb\b/.test(hint))
            return "usb";

        if (/bluez|bluetooth/.test(hint))
            return "bluetooth";

        // Built-in hardware (an internal speaker, an analog jack, the laptop
        // microphone) deliberately has no glyph of its own: the plain speaker
        // and microphone already *mean* "the one in the machine", so a
        // separate icon for it would only make the common case look special.
        // Which is also the fallback, so an unrecognised device reads as an
        // ordinary one rather than as an error.
        return generic;
    }

    // One device as the IPC prints it: which glyph it resolved to, whether it
    // is the current default, and its name. The glyph is the half that is
    // otherwise invisible from outside, and it is a heuristic over hints that
    // vary per machine — so it is worth being able to check without clicking.
    function describe(node, current): string {
        return (node === current ? "* " : "  ")
            + "[" + root.deviceIcon(node) + "] " + root.deviceName(node);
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
                lines.push("  " + root.describe(node, root.defaultOutput));
            lines.push("inputs:");
            for (const node of root.inputs)
                lines.push("  " + root.describe(node, root.defaultInput));
            return lines.join("\n");
        }
    }
}
