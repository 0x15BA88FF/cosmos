pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// What monitors Hyprland currently knows about. There is no monitor model
// in Quickshell's Hyprland API, so hyprctl is polled like the lid and
// keyboard state: a plug, unplug or layout change shows up in the next
// reading. The alerts diff the snapshot and treat the first reading as a
// baseline, never as a set of events
Singleton {
    id: root

    property var monitors: []

    // Demo override for the display alerts: null means "read hyprctl"
    property var simulatedMonitors: null

    readonly property var snapshot: simulatedMonitors !== null ? simulatedMonitors : root.monitors

    // Everything that makes a monitor layout distinct: which displays are
    // present, where they sit and how they are configured. Comparing this
    // string catches resolution and arrangement changes as well as hotplug
    readonly property string layoutKey: root.signature(root.snapshot)

    function signature(list) {
        return list.map(m => m.name + "@" + m.x + "," + m.y
            + ":" + m.width + "x" + m.height
            + "/" + Math.round(m.refresh || 0)).join("|");
    }

    function describe(monitor) {
        if (!monitor)
            return "display";

        let text = monitor.name;
        if (monitor.width && monitor.height)
            text += " · " + monitor.width + "×" + monitor.height;
        if (monitor.refresh) {
            const hz = monitor.refresh > 1000
                ? Math.round(monitor.refresh / 1000)
                : Math.round(monitor.refresh);
            text += " @" + hz + "Hz";
        }
        return text;
    }

    Process {
        id: scan

        command: ["hyprctl", "-j", "monitors"]

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text);
                    const list = Array.isArray(data) ? data.map(m => ({
                        name: m.name || "",
                        width: m.width || 0,
                        height: m.height || 0,
                        x: m.x || 0,
                        y: m.y || 0,
                        refresh: m.refreshRate || 0,
                        description: m.description || "",
                    })) : [];
                    root.monitors = list;
                } catch (e) {
                    // A partial read is not a layout change; keep the last
                    // good snapshot
                }
            }
        }
    }

    Timer {
        interval: 3000
        running: true
        repeat: true
        triggeredOnStart: true

        onTriggered: if (!scan.running)
            scan.running = true
    }

    // Display simulation IPC, for walking through the alerts without
    // physically plugging monitors in:
    //
    //   quickshell ipc call display-sim attach "DP-1" 1920 1080 0 0
    //   quickshell ipc call display-sim layout "DP-1" 2560 1440
    //   quickshell ipc call display-sim detach "DP-1"
    //   quickshell ipc call display-sim stop
    IpcHandler {
        target: "display-sim"

        function attach(name: string, width: int, height: int, x: int, y: int): void {
            const list = root.snapshot.filter(m => m.name !== name);
            list.push({
                name: name,
                width: width,
                height: height,
                x: x,
                y: y,
                refresh: 60000,
                description: name,
            });
            root.simulatedMonitors = list;
        }

        function detach(name: string): void {
            root.simulatedMonitors = root.snapshot.filter(m => m.name !== name);
        }

        function layout(name: string, width: int, height: int): void {
            root.simulatedMonitors = root.snapshot.map(m => m.name === name
                ? Object.assign({}, m, { width: width, height: height })
                : m);
        }

        function stop(): void { root.simulatedMonitors = null; }
    }
}
