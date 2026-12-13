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
// of the panel's three pages is showing. Each lives in a service rather than in
// the view because the rules about them are rules about *the panel* — "only one
// of these may be open" is not a property of either slider, and a flag per
// control would let two of them disagree, with the invariant re-asserted by
// whichever one changed last.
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

    // The third expansion, and the reason this is a string and not two
    // booleans: the night light's warmth opens under the brightness slider
    // exactly as a device list opens under an audio one. One value, so "only
    // one of these is ever open" stays true by construction rather than by
    // three flags agreeing.
    readonly property bool warmthMenuOpen: root.menu === "warmth"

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
    // page and sliders, "" for none: `power` from the header button,
    // `capture.screenshot` and `capture.video` from their Tools rows'
    // chevrons, `performance`, `theme` and `input` from their tiles'.
    // ControlGroupView draws it; the panel's two levels cross-fade between it
    // and the first (see ControlView.detailOpen).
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
        // A different second level means the passphrase that was half typed into
        // the last one is gone, which is the only honest thing to do with it.
        if (actionId !== root.group)
            root.authSsid = "";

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

    // ---- the two second levels that are not action groups -------------------
    //
    // The Wi-Fi network picker and the Bluetooth device list. They open where a
    // group opens, from the same gesture (the tile's chevron, a right click,
    // Shift+Enter), they replace the panel the same way, and Escape leaves them
    // the same way — so they are the *same slot*, and `group` holds them.
    //
    // One piece of state rather than two, and that is the whole reason these are
    // ids in here instead of a second property: "only one second level is ever
    // open" has to be true by construction. A `detail` property beside `group`
    // would be two flags whose agreement is maintained by whichever one changed
    // last, which is exactly what `menu` being one string instead of three
    // booleans already refuses.
    //
    // **They are not catalogue ids**, and the `@` is what says so: everything
    // else `group` holds is an `IslandAction.actionId`, and `ActionsService.node`
    // returns null for these — which is what the view switches on. The sigil
    // keeps them from ever colliding with a real node, and the catalogue does
    // have nodes called `wifi` and `bluetooth` (the radio toggles), so without
    // it they would.
    readonly property string wifiDetail: "@wifi"
    readonly property string bluetoothDetail: "@bluetooth"

    readonly property bool wifiDetailOpen: root.group === root.wifiDetail
    readonly property bool bluetoothDetailOpen: root.group === root.bluetoothDetail

    // Whether what is open is one of these rather than a group of actions. The
    // panel asks this to decide which surface draws the second level, and the
    // radios ask it to decide whether to scan.
    readonly property bool pickerOpen:
        root.wifiDetailOpen || root.bluetoothDetailOpen

    // ---- the passphrase a network is asking for -----------------------------
    //
    // The SSID whose password field is open, "" for none. One at a time, for the
    // reason one device list is: two open fields would be two places the next
    // keystroke could go.
    //
    // In the service rather than in the row that draws it because the row is a
    // *delegate* — the list reorders on every scan as signal strengths move, so
    // the item holding "the field is open here" is destroyed and rebuilt
    // underneath the user's fingers. Keyed by SSID and not by index for the same
    // reason (DI-016: a view can be unloaded, a session must not be).
    property string authSsid: ""

    readonly property bool authOpen: root.authSsid !== ""

    function askAuth(ssid: string): void {
        root.authSsid = String(ssid ?? "");
    }

    function clearAuth(): void {
        root.authSsid = "";
    }

    // Close whichever expansion is open. One call, so Escape and back() cannot
    // disagree about what "leave this" means inside the panel.
    function closeInline(): void {
        root.authSsid = "";
        root.menu = "";
        root.group = "";
    }

    // ---- which page the panel is showing --------------------------------
    //
    // The three pages, in order, and which one is up.
    //
    // **These are categories, not overflow**, and that is the difference
    // between this and the paged grid it replaces. That grid was fourteen
    // tiles cut into two anonymous screenfuls by nothing but how many fitted,
    // with a row of dots saying which half you had landed on; a setting you
    // wanted was behind a scroll you had to take on faith. A named page is
    // something you aim at — which is also what lets the rail be an indicator
    // *and* a control, where a 5px dot could only ever be the former.
    //
    // Named here rather than numbered in the view for the reason
    // ClockPanelService.pages is: the rail counts these, the pager lays them
    // out, and the IPC addresses them, so adding a page is appending a name
    // here and a component to ControlView. The names are also what the IPC and
    // `control state` speak, so a script says `control view tools` rather than
    // counting pages.
    readonly property var pages: ["connect", "system", "tools"]

    // Session state, here for the same reason the open device list is: a view
    // can be unloaded and a session must not be (DI-016), so opening the Tools
    // page and then opening a device list must not put the panel back on
    // Connect.
    property int page: 0

    readonly property int pageCount: root.pages.length
    readonly property int lastPage: root.pageCount - 1
    readonly property string pageName: root.pages[root.page] ?? "connect"

    function setPage(index: int): void {
        root.page = Math.max(0, Math.min(index, root.lastPage));
    }

    function pageIndex(name: string): int {
        return root.pages.indexOf(String(name ?? ""));
    }

    function showPage(name: string): void {
        const at = root.pageIndex(name);
        if (at >= 0)
            root.setPage(at);
    }

    // One step, clamped rather than wrapped — the clock panel's reasoning
    // exactly: the rail says "you are here in a short line", and a line has
    // ends. The island's *view* cycle wraps because it is a cycle and says so.
    //
    // No `maxPage` argument, unlike the paged grid's own scroll: that one had to
    // be told the bound because only the view knew how many tiles it had drawn.
    // The pages are named here, so the bound is here too.
    function cyclePage(delta: int): bool {
        const next = Math.max(0, Math.min(root.page + delta, root.lastPage));
        if (next === root.page)
            return false;

        root.page = next;
        return true;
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

    // Leaving the control center takes the list with it. The timer has to go
    // too: a pick 180ms before the panel closed would otherwise fire into the
    // next time it opens and close a list the user had just asked for.
    //
    // `page` is deliberately left alone. This used to reset it to Connect on
    // every call — called on every open *and* every close — so the panel
    // forgot which page you were on even within the same island session: open
    // on Tools, back out, open again, and it was Connect again. A page is
    // where you are in this panel, not a transient expansion like the device
    // lists and groups `closeInline` drops, so it survives the same way the
    // keyboard ring's own per-context focus memory does (see
    // IslandModule.focusMemory) — until something asks for a specific one
    // (`showPage`, `openPage` from the capture indicator), the panel opens
    // wherever it was left.
    function reset(): void {
        pickClose.stop();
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
            root.openMenu(value === "output" || value === "input"
                || value === "warmth" ? value : "");
        }

        function toggleMenu(kind: string): void { root.toggleMenu(String(kind)); }
        function closeMenu(): void { root.closeMenu(); }

        // quickshell ipc call control group capture.screenshot
        function group(actionId: string): void { root.openGroup(String(actionId)); }
        function toggleGroup(actionId: string): void { root.toggleGroup(String(actionId)); }
        function closeGroup(): void { root.closeGroup(); }

        // The panel's own two second levels, which are not catalogue groups —
        // see `wifiDetail` above. Named rather than spelled with their sigil, so
        // a script says what it means:
        //
        //   quickshell ipc call control picker wifi
        //   quickshell ipc call control picker none
        function picker(kind: string): bool {
            const value = String(kind).toLowerCase();

            if (value === "wifi")
                root.openGroup(root.wifiDetail);
            else if (value === "bluetooth" || value === "bt")
                root.openGroup(root.bluetoothDetail);
            else if (value === "none" || value === "")
                root.closeGroup();
            else
                return false;

            return true;
        }

        // Open the passphrase field on one network, which is what clicking a
        // secured network you have never joined does — the picker has to be
        // open for anything to draw it:
        //
        //   quickshell ipc call control auth "Some SSID"
        //   quickshell ipc call control auth ""
        function auth(ssid: string): void { root.askAuth(String(ssid)); }

        // The power actions are a group like any other now:
        //   quickshell ipc call control group power

        // quickshell ipc call control page 2
        function page(index: int): void { root.setPage(index); }

        // Open the panel *and* land on a page, which is what a script driving
        // this from outside almost always wants — the capture indicator's own
        // route in. `view` below only moves a panel that is already up.
        //
        //   quickshell ipc call control openPage tools
        function openPage(name: string): void {
            IslandService.openControlPage(String(name));
        }

        // Named "view" and not "show", for the reason the clock panel's is: the
        // CLI has its own `ipc show` subcommand and would reject
        // `ipc call control show tools` before it ever reached the shell.
        //
        //   quickshell ipc call control view tools
        function view(name: string): void { root.showPage(String(name)); }
        function next(): bool { return root.cyclePage(1); }
        function previous(): bool { return root.cyclePage(-1); }

        function state(): string {
            return JSON.stringify({
                menu: root.menu,
                group: root.group,
                page: root.page,
                pageName: root.pageName,
                picker: root.wifiDetailOpen ? "wifi"
                    : root.bluetoothDetailOpen ? "bluetooth" : null,
                authSsid: root.authSsid,
                pages: root.pages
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
