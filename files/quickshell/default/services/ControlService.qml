pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// What is open *inside* the control center.
//
// Which surface the island is showing is IslandService's
// (`IslandService.controlOpen`); this is the control center's own internal
// state, the same split LauncherService has with the launcher. The view
// renders it and owns none of it, because a view can be unloaded and a
// session must not be (DI-016).
//
// Three pieces of session state: which slider has its device list expanded,
// which group of actions the panel has opened as its second level, and which
// page the grid is on. Each lives in a service rather than in the view because
// the rules about them are rules about *the panel* — "only one of these may be
// open" is not a property of either slider, and a flag per control would let
// two of them disagree, with the invariant re-asserted by whichever one changed
// last.
Singleton {
    id: root

    // Which inline device list is expanded: "output" under the volume slider,
    // "input" under the mic slider, "" for neither.
    //
    // One string rather than two booleans is what makes "only one open at a
    // time" true by construction instead of by maintenance.
    property string menu: ""

    readonly property bool menuOpen: root.menu !== ""

    readonly property bool outputMenuOpen: root.menu === "output"
    readonly property bool inputMenuOpen: root.menu === "input"

    // Open one list, closing whichever was open. Re-opening the one already
    // showing closes it, so a second right-click on the same slider is a
    // toggle.
    function toggleMenu(kind: string): void {
        root.openMenu(root.menu === kind ? "" : kind);
    }

    function openMenu(kind: string): void {
        root.menu = kind;

        // One inline expansion at a time — see `group`
        if (kind !== "")
            root.group = "";
    }

    function closeMenu(): void {
        root.menu = "";
    }

    // ---- the group of actions the panel has opened ------------------------
    //
    // The catalogue node whose actions the panel is showing *instead of* its
    // grid and sliders, "" for none: `power` from the header button,
    // `capture.screenshot` from the Screenshot tile, `capture.video` from the
    // Screen recording one. ControlGroupView draws it; the panel's two levels
    // cross-fade between it and the first (see ControlView.detailOpen).
    //
    // A second property rather than a fourth value of `menu` because they are
    // different *kinds* of thing — a device list is an expansion inside the
    // panel, a group replaces it — and a caller only ever asks about one of
    // them. But **only one may be open**: opening either closes the other,
    // because a device list under a grid that is sliding out has nowhere to be,
    // and because the panel's height is a step function of this state.
    property string group: ""

    readonly property bool groupOpen: root.group !== ""

    // Whether the panel has anything open inside it at all. What the back
    // stack and Escape ask, so neither has to know which of the two it is.
    readonly property bool inlineOpen: root.menuOpen || root.groupOpen

    function openGroup(actionId: string): void {
        root.group = actionId;

        if (actionId !== "")
            root.menu = "";
    }

    function toggleGroup(actionId: string): void {
        root.openGroup(root.group === actionId ? "" : actionId);
    }

    function closeGroup(): void {
        root.group = "";
    }

    // Close whichever expansion is open. One call, so Escape and back() cannot
    // disagree about what "leave this" means inside the panel.
    function closeInline(): void {
        root.menu = "";
        root.group = "";
    }

    // ---- the toggle grid's page -----------------------------------------
    //
    // Which page of tiles the grid is showing. Session state, here for the
    // same reason the open device list is: a view can be unloaded and a
    // session must not be (DI-016), so paging to the Tailscale tile and then
    // opening a device list must not put the grid back at the top.
    //
    // A *page* rather than a row offset, and that is what makes paging exact.
    // Scrolling moves a whole grid at a time, so the thing being tracked is
    // which grid — and with a tile count that is not a multiple of the row
    // count, a row offset cannot express that: the last page is clamped short,
    // and two different pages would then round to the same row. Keeping the
    // page and deriving the row (ControlView.toggleLine) means the position
    // indicator and the scroll agree by construction.
    property int togglePage: 0

    // Page by `delta` grids, clamped to what the grid can show. The bound is
    // passed in rather than held here because only the view knows how many
    // tiles it drew — they are hand-written, one per service, not a model this
    // could count. Position here, extent there, and neither holds a copy of
    // the other's fact.
    function scrollToggles(delta: int, maxPage: int): void {
        root.setTogglePage(root.togglePage + delta, maxPage);
    }

    // Page to an exact grid, clamped the same way. This is the keyboard's
    // route in: the ring walks every tile the grid has and the page follows
    // whichever one it reaches, so a setting two pages along is reachable
    // without the pointer (see ControlView.keyboardReveal).
    function setTogglePage(page: int, maxPage: int): void {
        const limit = Math.max(0, maxPage);
        root.togglePage = Math.max(0, Math.min(page, limit));
    }

    // ---- picking a device ------------------------------------------------
    //
    // Selecting a row sets the default and then leaves the list up for a
    // moment before closing it. The pause is the point: the tick moves to the
    // row that was clicked, and a list that vanished on the same frame would
    // never show that it had. Long enough to read, short enough not to feel
    // like a delay.
    readonly property int pickDelay: 180

    Timer {
        id: pickClose

        interval: root.pickDelay
        repeat: false

        // Closes whatever is open rather than the kind that was picked: a
        // pick can only come from the list that is showing, and if something
        // else has swapped it in the meantime that list is the one the user is
        // now looking at — closing it is still the right answer, and closing
        // "the one from 180ms ago" would not be.
        onTriggered: root.closeMenu()
    }

    // Called by a device row once it has set the default
    function picked(): void {
        pickClose.restart();
    }

    // Leaving the control center takes the list and the grid's position with
    // it. The timer has to go too: a pick 180ms before the panel closed would
    // otherwise fire into the next time it opens and close a list the user had
    // just asked for.
    // next time it opens and close a list the user had just asked for.
    function reset(): void {
        pickClose.stop();
        root.togglePage = 0;
        root.closeInline();
    }

    // Control-centre IPC. The surface is otherwise only reachable by clicking
    // the island, and the inline lists only by right-clicking a slider, so
    // this is how the behaviour is exercised from a script:
    //
    //   quickshell ipc call control menu output
    //   quickshell ipc call control state
    IpcHandler {
        target: "control"

        function menu(kind: string): void {
            const value = String(kind).toLowerCase();
            root.openMenu(value === "output" || value === "input" ? value : "");
        }

        function toggleMenu(kind: string): void { root.toggleMenu(String(kind)); }
        function closeMenu(): void { root.closeMenu(); }

        // quickshell ipc call control group capture.screenshot
        function group(actionId: string): void { root.openGroup(String(actionId)); }
        function toggleGroup(actionId: string): void { root.toggleGroup(String(actionId)); }
        function closeGroup(): void { root.closeGroup(); }

        // The power actions are a group like any other now:
        //   quickshell ipc call control group power

        // quickshell ipc call control scrollToggles 1 2
        function scrollToggles(delta: int, maxPage: int): void {
            root.scrollToggles(delta, maxPage);
        }

        // quickshell ipc call control page 2 2
        function page(index: int, maxPage: int): void {
            root.setTogglePage(index, maxPage);
        }

        function state(): string {
            return JSON.stringify({
                menu: root.menu,
                group: root.group,
                togglePage: root.togglePage
            });
        }

        // Which controls the panel is actually offering, and why.
        //
        // The panel hides a control whose hardware is absent, so "the mic
        // slider is not there" and "the mic slider is broken" look identical
        // from outside — and each of these flags comes from a different
        // subsystem (sysfs, pipewire, NetworkManager, BlueZ), any of which can
        // be the one that is not ready. This is the fastest answer to which.
        function hardware(): string {
            return JSON.stringify({
                backlight: BacklightService.ready,
                backlightDevice: BacklightService.device,
                sink: VolumeService.sinkReady,
                source: VolumeService.sourceReady,
                sourceNode: AudioDevicesService.deviceName(AudioDevicesService.defaultInput),
                wifi: NetworkService.wifiPresent,
                bluetooth: BluetoothService.adapterPresent,
                outputs: AudioDevicesService.outputs.length,
                inputs: AudioDevicesService.inputs.length
            });
        }
    }
}
