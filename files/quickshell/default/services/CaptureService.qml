pragma Singleton

import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import QtQuick

// What applications are capturing right now: microphone, camera and screen
// streams grouped straight off the pipewire graph. A capture exists only
// while a client holds the stream open, so a group going from empty to
// populated is a "started" event and the reverse is a "stopped" event.
// Screen capture also listens to Hyprland's screencopy event because
// wlr-screencopy clients (OBS's wlrobs, grim, …) never touch pipewire.
//
// The alerts own their presentation and transitions; this service only
// answers the question of what is live and who is doing it
Singleton {
    id: root

    // Node properties are only live while an object is bound by a tracker.
    // Binding every node is what makes media.class / media.role / app names
    // readable, and the pipewire models are not reactive to content changes
    // through .values, so the two ticks below force the bindings to refresh
    // when nodes or links come and go
    property int nodesTick: 0

    property int linksTick: 0

    PwObjectTracker {
        objects: {
            const tick = root.nodesTick; // keeps the tracker fresh
            return Pipewire.nodes.values;
        }
    }

    Connections {
        target: Pipewire.nodes

        function onRowsInserted() { root.nodesTick++; }

        function onRowsRemoved() { root.nodesTick++; }
    }

    Connections {
        target: Pipewire.links

        function onRowsInserted() { root.linksTick++; }

        function onRowsRemoved() { root.linksTick++; }
    }

    // Screenshot and recording tools that use wlr-screencopy (OBS's wlrobs
    // source, grim, …) never appear in pipewire, but Hyprland announces them
    // on its event socket. Quickshell already owns that connection, so the
    // raw event signal gives us the screencast events without a helper
    // process to babysit. Pipewire remains the path for portal screen casts
    property bool screencastActive: false

    // Monitor name or window title of the most recent screencast, used as
    // the detail line when the pipewire graph has no app name to show
    property string screencastTarget: ""

    Connections {
        target: Hyprland

        function onRawEvent(event) {
            if (event.name !== "screencast" && event.name !== "screencastv2")
                return;

            const payload = String(event.data).split(",");
            root.screencastActive = payload[0] === "1";

            if (event.name === "screencastv2" && payload.length >= 3)
                root.screencastTarget = payload.slice(2).join(",");
        }
    }

    // The pipewire sync is asynchronous: on shell start the graph is empty
    // for a moment before the existing nodes land. Alerts arm only once it
    // has settled, so a capture that was already running at startup seeds
    // the baseline instead of looking like a fresh start. A short settle
    // after ready lets node properties arrive before the baseline is read
    readonly property bool synced: Pipewire.ready

    readonly property bool ready: root.synced && root.settled

    property bool settled: false

    Timer {
        id: settle

        interval: 300
        onTriggered: root.settled = true
    }

    Component.onCompleted: if (root.synced)
        settle.restart()

    onSyncedChanged: {
        root.settled = false;
        if (root.synced)
            settle.restart();
    }

    function mediaClass(node) {
        return node ? (node.properties["media.class"] ?? "") : "";
    }

    function role(node) {
        return node ? (node.properties["media.role"] ?? "") : "";
    }

    function isScreenRole(value) {
        return value === "Screen"
            || value === "ScreenShare"
            || value === "ScreenCast";
    }

    // xdg-desktop-portal-hyprland publishes a screen cast as a Video/Source
    // named xdph-streaming-…; the node exists only while the session runs.
    // Other portal backends may instead mark their source with a Screen
    // media role, which the checks below also accept
    function isScreenSource(node) {
        if (root.mediaClass(node) !== "Video/Source")
            return false;

        if ((node.name ?? "").startsWith("xdph-streaming-"))
            return true;

        return root.isScreenRole(root.role(node));
    }

    function isScreenStream(node) {
        return root.mediaClass(node) === "Stream/Input/Video"
            && root.isScreenRole(root.role(node));
    }

    // A client consuming a portal screen cast may not copy the Screen role
    // onto its own stream, so follow the link back to the source as well.
    // This keeps a screen share from also looking like a camera capture
    function consumesScreen(node) {
        const tick = root.linksTick;

        for (const link of Pipewire.links.values)
            if (link.target === node && root.isScreenSource(link.source))
                return true;

        return false;
    }

    function isScreen(node) {
        return root.isScreenSource(node)
            || root.isScreenStream(node)
            || (root.mediaClass(node) === "Stream/Input/Video" && root.consumesScreen(node));
    }

    // Camera streams are video capture clients. The role is the strongest
    // signal; otherwise the stream is a camera if it is linked to a video
    // source that is not one of the portal's screen sources. A bare video
    // stream with no links yet is ignored rather than misreported
    function isCamera(node) {
        if (root.mediaClass(node) !== "Stream/Input/Video" || root.isScreen(node))
            return false;

        if (root.role(node) === "Camera")
            return true;

        const tick = root.linksTick;

        for (const link of Pipewire.links.values)
            if (link.target === node
                    && root.mediaClass(link.source) === "Video/Source"
                    && !root.isScreenSource(link.source))
                return true;

        return false;
    }

    // The shell's own audio tap: the expanded media card launches cava to
    // draw the playback spectrum, and that capture flows through the default
    // source while the card is open. It is the shell listening to its own
    // audio, not a person capturing the microphone, so it never counts as a
    // capture for the privacy indicator or the alert it drives
    function isCava(node) {
        const name = root.appName(node).toLowerCase();
        return name.includes("cava");
    }

    // Streams are what clients create; the portal's screen source is the
    // exception, a node of its own that represents the outgoing capture.
    // The class is the reliable marker — PwNode.isStream only matches nodes
    // pipewire itself flags as streams, which misses some adapters
    readonly property var streams: {
        const tick = root.nodesTick;

        return Pipewire.nodes.values.filter(node =>
            node.ready && (root.mediaClass(node).startsWith("Stream/")
                || root.isScreenSource(node)));
    }

    // A screen cast may carry system audio as another capture stream; that
    // is not a microphone, so streams the portal marks as Screen stay out.
    // The media card's own cava spectrum tap is the same shape of thing and
    // is filtered out as well
    readonly property var microphones: streams.filter(node =>
        root.mediaClass(node) === "Stream/Input/Audio"
            && !root.isScreenRole(root.role(node))
            && !root.isCava(node))

    readonly property var cameras: streams.filter(node => root.isCamera(node))

    readonly property var screens: streams.filter(node => root.isScreen(node))

    // One flag for the screen view: either pipewire knows about a cast or
    // Hyprland's screencopy event said a client is capturing
    readonly property bool screenActive: root.screencastActive || root.screens.length > 0

    // The application behind a stream, for the alert's dim detail line.
    // Portal-owned screen streams carry the portal's name, which says
    // nothing useful about what is sharing, so they fall through to the
    // node description or nothing at all
    function appName(node) {
        const props = node.properties;

        const app = props["application.name"] ?? "";
        if (app && !app.startsWith("xdg-desktop-portal"))
            return app;

        return props["node.description"] ?? "";
    }

    // Distinct application names for a group of streams, in the order the
    // stream list reports them
    function describe(nodes) {
        const names = [];

        for (const node of nodes) {
            const name = root.appName(node);
            if (name && !names.includes(name))
                names.push(name);
        }

        return names.join(", ");
    }
}
