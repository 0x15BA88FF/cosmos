// The page-dot Repeater's delegate reads `root` from this file. Bound makes
// that capture explicit and checked at compile time rather than resolved
// through the creation context at runtime, which is the mechanism behind the
// standing delegate warnings elsewhere (DI-021). It is the file's only nested
// component, and it declares its `index` required.
pragma ComponentBehavior: Bound

import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

// The control centre: quick settings as a surface inside the island.
//
// An overlay view like the launcher and an icon's menu — out of the scroll
// cycle, entered deliberately (clicking the connectivity indicator), left
// through the island's back gesture — and panel-shaped while it is up.
//
// One vertical stack at a fixed content width: a power button in the corner,
// then a 2-column grid of tiles four rows tall that pages sideways, then the
// brightness, volume and microphone sliders.
//
// **This is the only place the shell's quick settings and its actions live.**
// Both used to be rows of bare circles — the toggles here, the actions in a
// cycle view of their own two scrolls away — and a circle can say a glyph is
// lit and nothing else. A tile says what the control is called and what it is
// doing: which SSID, which power profile, how warm the night light is, why
// Tailscale cannot be clicked, which mode a recording will use, whether one is
// running. That is the whole argument for the grid, and it holds for an action
// exactly as well as for a setting — which is why the actions view is gone
// rather than moved.
//
// An action with options behind it — the screenshot modes, a recording's mode,
// timer and microphone, an audio recording's pause — wears a chevron and
// expands them as a strip under the grid (see groupStrip). Nothing in this file
// names a command: a tile calls the service that owns the state, or runs the
// catalogue node by id. The catalogue is still the one place an action is
// described, and still feeds the launcher's actions mode and the `actions` IPC
// unchanged.
//
// Only the grid pages. The header and the sliders stay where they are, which
// is why the wheel handler is scoped to the grid's own bounds — a wheel over
// the panel would otherwise have to choose between paging settings and
// moving a level.
//
// Each control carries its own dim surface — a capsule behind a tile, the
// track behind a slider — and nothing groups them. There is no card around the
// grid and none around the sliders: a box around a set of controls that already
// have shapes of their own would be a second outline inside the island's, and
// the stack's spacing already says which controls belong together.
//
// This view renders service state and owns none of it. The radios are
// NetworkService's and BluetoothService's, airplane mode is RadioService's,
// the audio levels and devices are VolumeService's and AudioDevicesService's,
// brightness is BacklightService's, and which device list is expanded is
// ControlService's. Every gesture here calls out to one of them, which is what
// makes the system the single source of truth: a keybind or another
// application moving a level moves this panel, because there is no local copy
// for the two to disagree about (and see DI-016 — a view can be unloaded, a
// session must not be).
Item {
    id: root

    // ---- metrics the slot publishes to the pill -------------------------
    readonly property real horizontalPadding: Config.controlPadding
    readonly property real verticalPadding: Config.controlPadding

    // ---- hardware presence ----------------------------------------------
    //
    // Missing hardware hides its control rather than disabling it. A greyed
    // row still says "this machine can do this, but not now", which is a
    // different and wrong message on a desktop with no backlight or no
    // microphone — and a dead control the user can aim at is worse than one
    // that was never offered.
    //
    // The toggles are the exception: Wi-Fi and Bluetooth hold the grid's
    // shape, so they stay in place while absent and read "No adapter". A 2x2
    // grid that reflowed to 2x1 because Bluetooth is missing would move the
    // sliders underneath it, and the grid is also the clearest place to *say*
    // that a radio is absent.
    readonly property bool hasBacklight: BacklightService.ready

    // "Is there an audio control to show?" and "can its level be driven right
    // now?" are two different questions, and conflating them strands the user.
    //
    // Measured on this machine: the default source is EasyEffects' virtual
    // node, which publishes no audio interface — so `sourceReady` is false
    // while two real hardware microphones sit in the device list. Hiding the
    // whole control on `sourceReady` would have taken away the one thing that
    // fixes that, because the input list is reached by right-clicking the mic
    // slider.
    //
    // So presence is "is there anything to pick", and liveness is "can this
    // one be driven". A control whose device cannot report a level still
    // appears, dimmed, and still opens its list.
    readonly property bool sinkLive: VolumeService.sinkReady
    readonly property bool sourceLive: VolumeService.sourceReady

    readonly property bool hasOutput:
        root.sinkLive || AudioDevicesService.outputs.length > 0

    readonly property bool hasInput:
        root.sourceLive || AudioDevicesService.inputs.length > 0

    readonly property bool wifiPresent: NetworkService.wifiPresent
    readonly property bool bluetoothPresent: BluetoothService.adapterPresent

    // ---- the panel's own height -----------------------------------------
    //
    // Computed from state, deliberately, rather than read back off the
    // Column below — and this is the one thing in this file to understand
    // before changing it.
    //
    // `implicitHeight` is the pill's layout input: it reaches the panel
    // through the slot's `contentHeight` and the pill eases to it over
    // `durationStandard` through its own unconditional `Behavior on height`.
    // So it must be a *step* function of state. Reading it back off the
    // Column would make it a function of the device list's animated height,
    // which is the shape of DI-004 (a layout input derived from an animated
    // value) and the pill's Behavior would then be chasing a moving target:
    // the morph would take half again as long and stand still at one end of
    // it. Animating `implicitHeight` directly is DI-020, the same mistake
    // from the other side.
    //
    // The list's own height animates on exactly the same duration and easing,
    // started by the same state change — so the two stay in lockstep frame by
    // frame. That is what makes the content below the list push down at
    // precisely the rate the panel grows: one apparent motion, nothing
    // clipped at the bottom edge on the way, and no second animation chasing
    // the first.
    //
    // Fixed at three rows whatever the tile count, which is the whole point of
    // scrolling the grid: adding a setting must not change the panel's shape.
    readonly property real togglesHeight: Config.controlTogglesHeight

    // ---- the toggle grid's pages -----------------------------------------
    //
    // How many tiles are written out below. A number rather than a count,
    // because the tiles are hand-written — one per service, each with its own
    // bindings — and there is no model to measure. It is asserted here so the
    // page arithmetic and the markup have one place to disagree loudly rather
    // than silently.
    readonly property int toggleCount: 19

    readonly property int perPage: 2 * Config.controlToggleRows

    readonly property int pageCount:
        Math.max(1, Math.ceil(root.toggleCount / root.perPage))

    readonly property int maxPage: root.pageCount - 1

    readonly property bool togglesScrollable: root.pageCount > 1

    // Clamped here as well as in ControlService, because the bound is a
    // property of the markup and the markup can change under a page that was
    // legal when it was set
    readonly property int togglePage:
        Math.min(ControlService.togglePage, root.maxPage)

    // How far one page is from the next. A gap wider than the panel, so the
    // page waiting off the right edge cannot show a sliver of its first column
    // while the strip is mid-slide.
    readonly property real pageStride: root.width + Config.controlTileGap

    // A slot's place in the strip: which page it is on, then where in that
    // page's 2x3 it sits. All a fixed grid needs, and it means adding a toggle
    // is appending a tile with the next number rather than restructuring the
    // markup around it.
    function slotX(slot: int): real {
        const page = Math.floor(slot / root.perPage);
        const column = (slot % root.perPage) % 2;

        return page * root.pageStride
            + column * ((root.width - Config.controlTileGap) / 2
                        + Config.controlTileGap);
    }

    function slotY(slot: int): real {
        const line = Math.floor((slot % root.perPage) / 2);
        return line * (Config.controlTileHeight + Config.controlTileGap);
    }

    // Which page a slot sits on. The only thing about the strip's layout the
    // keyboard needs to know (see keyboardReveal).
    function slotPage(slot: int): int {
        return Math.floor(slot / root.perPage);
    }

    // ---- what each input can reach ---------------------------------------
    //
    // Every tile stays in the scene, whether its page is showing or two pages
    // away, and nothing hides the ones off-page. The pointer cannot reach them
    // anyway, for a reason that is geometry rather than a flag: a page is a
    // whole `pageStride` — the panel's width plus the gap — from the next, so
    // an off-page tile sits entirely outside the panel, and the island's
    // layer-shell input mask is `hoverCatcher`, which covers the panel and no
    // more. A point over an off-page tile is not in the mask, so the
    // compositor does not deliver it to this window at all; the grid's clip is
    // the second line of defence and keeps them out of the frame.
    //
    // Measured with the panel open (`islandDebug geom`, then
    // `islandDebug scene`): mask x 158..482, and the first tile of the next
    // page realised at window x 582 — a page width outside it, `visible: true`
    // and unreachable.
    //
    // That is what makes it safe to leave them reachable by the *keyboard*,
    // which is the point. Off-page tiles used to be `visible: false` — one
    // flag taking them out of both reaches at once, on DI-008's reasoning —
    // and the cost was that the ring could only ever walk the six tiles on
    // screen. Seven of the thirteen settings had no keyboard route at all:
    // the only way to the Tailscale tile was to scroll the grid with a
    // pointer. Now the ring walks every tile and *the page follows the ring*,
    // so paging is a view of the grid rather than a gate on it.
    //
    // This panel is laid out in two dimensions — a 2-column grid over
    // full-width sliders — so its arrow keys mean directions on screen rather
    // than steps along the order the controls are written in. The island
    // resolves them geometrically for any surface that says so; see
    // IslandModule.moveSpatial for how, and for why the one surface that says
    // so is this one.
    readonly property bool keyboardSpatial: true

    // Three hooks keep the rest honest, duck-typed on the view the way every
    // other keyboard opt-in in the island is (IslandModule.revealSelection).

    // The ring moved: page to the tile it landed on. A target that is not one
    // of these tiles — the power button, a slider, a device row — is left
    // alone, which is what makes this safe to call for every move.
    function keyboardReveal(item): void {
        const slot = root.tileSlot(item);
        if (slot < 0)
            return;

        ControlService.setTogglePage(root.slotPage(slot), root.maxPage);
    }

    // The view moved: a page turned under the ring — by wheel, by IPC — and
    // the selected tile may now be a page away, clipped out of sight while
    // Enter still activated it. The answer is the tile standing in the same
    // cell of the page now showing, so the ring stays where the user left it
    // on screen instead of following the content off it.
    function keyboardRetarget(item) {
        const slot = root.tileSlot(item);
        if (slot < 0 || root.slotPage(slot) === root.togglePage)
            return null;

        // Walking back from that cell towards the page's first covers the case
        // where it does not exist: thirteen tiles over three pages of six
        // leaves the last page one tile deep. The nearest tile above is still
        // on the page the user is looking at, which is the whole requirement.
        const first = root.togglePage * root.perPage;

        for (let at = first + (slot % root.perPage); at >= first; at--) {
            const tile = at < pages.children.length ? pages.children[at] : null;
            if (tile)
                return tile;
        }

        return null;
    }

    // Sideways out of the grid: turn the page, and answer with the tile that
    // comes into view on the other side of it.
    //
    // The ring reaches the next page by geometry alone in the ordinary case —
    // the tile to the right of the last column *is* the next page's first
    // column, one page-width away (IslandModule.moveSpatial). This is for the
    // rows where that tile does not exist: thirteen tiles over three pages of
    // six leaves the last page one tile deep, so Right from the bottom row had
    // nothing in its row to find and the third page was unreachable from
    // anywhere but the top one.
    //
    // Entering from the left lands in the first column and from the right in
    // the last, in the row the move came from — then walking back towards the
    // page's first cell for the rows a short page does not have. Only the last
    // page can be short, so the walk never runs when moving left.
    function keyboardPageStep(item, direction) {
        const slot = root.tileSlot(item);
        if (slot < 0)
            return null;

        const page = root.slotPage(slot) + direction;
        if (page < 0 || page > root.maxPage)
            return null;

        const row = Math.floor((slot % root.perPage) / 2);
        const first = page * root.perPage;

        for (let at = first + row * 2 + (direction > 0 ? 0 : 1); at >= first; at--) {
            const tile = at < pages.children.length ? pages.children[at] : null;
            if (tile)
                return tile;
        }

        return null;
    }

    // A tile's slot number is its place among the strip's children, which is
    // the order the slots are written in below — so the arithmetic that
    // places a tile and the number the keyboard reads it back by cannot drift
    // apart. -1 for anything that is not a tile.
    function tileSlot(item): int {
        if (!item)
            return -1;

        for (let i = 0; i < pages.children.length; i++) {
            if (pages.children[i] === item)
                return i;
        }

        return -1;
    }

    // Paging the grid to the tile whose options have just been expanded.
    //
    // A group can be opened from outside this panel — the capture indicator in
    // the island's default view, `actions open capture.video` — and the strip
    // would then appear under a page its owning tile is not on, reading as a
    // strip that belongs to nothing. The tiles declare which group they own, so
    // the answer comes from the markup rather than from a second list of slot
    // numbers kept in step with it by hand.
    readonly property string openGroup: ControlService.group

    onOpenGroupChanged: root.revealGroupOwner()

    function revealGroupOwner(): void {
        const slot = root.slotForGroup(root.openGroup);
        if (slot < 0)
            return;

        ControlService.setTogglePage(root.slotPage(slot), root.maxPage);
    }

    function slotForGroup(actionId: string): int {
        if (String(actionId ?? "") === "")
            return -1;

        for (let i = 0; i < pages.children.length; i++) {
            if (pages.children[i].group === actionId)
                return i;
        }

        return -1;
    }

    // Where the strip currently sits. The island watches this to keep the
    // selection ring mapped to its tile while the page slides underneath it:
    // mapToItem() is not reactive, so a target that moves needs something to
    // tell the ring to re-read it (see IslandModule.layoutTick).
    readonly property real pageOffset: pages.x

    // ---- the capture actions' state, as a tile reads it -------------------

    readonly property string videoModeName: {
        if (RecorderService.videoMode === "fullscreen")
            return "Fullscreen";
        if (RecorderService.videoMode === "window")
            return "Window";
        return "Region";
    }

    // Every status line here is sized against what a tile actually has room
    // for: 89px of text, or 68px on the three with a chevron level with the
    // status line. Measured with FontMetrics at the sizes the tile draws —
    // "Region, window or screen" came to 141px and would have elided to
    // "Region, wi…", which says less than nothing.
    readonly property string screenshotStatus: {
        if (!ToolsService.has("grim"))
            return "Unavailable";
        if (RecorderService.screenshotDelay > 0)
            return "Timer " + RecorderService.screenshotDelay + "s";
        return "Pick a mode";
    }

    readonly property string videoStatus: {
        if (!ToolsService.has("wf-recorder"))
            return "Unavailable";
        if (RecorderService.screenRecording)
            return "Recording";

        // The mode only. "Fullscreen · mic" is 86px against this tile's 68,
        // and the microphone is a lit toggle in the view the chevron opens —
        // which is where it was set and the one place it can be read without
        // guessing.
        return root.videoModeName;
    }

    readonly property string audioStatus: {
        if (!ToolsService.has("pw-record"))
            return "Unavailable";
        if (RecorderService.audioPaused)
            return "Paused";
        if (RecorderService.audioRecording)
            return "Recording";
        return "Off";
    }

    // ---- the power-profile tile ------------------------------------------

    readonly property string powerProfileIcon:
        TogglesService.powerProfile === "savings" ? "leaf"
        : TogglesService.powerProfile === "performance" ? "zap" : "scale"

    // Steps savings → balanced → performance → savings, skipping a profile the
    // firmware does not offer so the cycle cannot land on a write
    // power-profiles-daemon would refuse.
    function cyclePowerProfile(): void {
        const order = TogglesService.hasPerformanceProfile
            ? ["savings", "balanced", "performance"]
            : ["savings", "balanced"];

        const at = order.indexOf(TogglesService.powerProfile);
        TogglesService.setPowerProfile(order[(at + 1) % order.length]);
    }
    // Sliders present on this machine, which is what decides both the gaps
    // between them and the total
    readonly property int sliderCount:
        (root.hasBacklight ? 1 : 0) + (root.hasOutput ? 1 : 0) + (root.hasInput ? 1 : 0)

    readonly property real slidersHeight: root.sliderCount === 0 ? 0
        : root.sliderCount * Config.controlSliderHeight
          + (root.sliderCount - 1) * Config.controlSliderSpacing

    // The expanded list's contribution: its own target height, which already
    // carries the gap above it (see ControlDeviceList.openHeight). Read as a
    // sum rather than picked with a conditional because only one list can ever
    // be open — the other term is 0 by construction, and a sum cannot get the
    // choice wrong the way a chain of ifs can drift out of step with
    // ControlService.menu.
    readonly property real menuHeight:
        outputs.targetHeight + inputs.targetHeight

    // The section gap only exists when there is something on both sides of it
    readonly property real sectionGap:
        root.sliderCount > 0 ? Config.controlSectionGap : 0

    // ---- the panel's two levels ------------------------------------------
    //
    // The first is the panel itself: header, grid, sliders. The second is one
    // group of actions as a surface of its own (ControlGroupView) — entering
    // one replaces the first rather than expanding inside it, which is what
    // makes a group look like somewhere you went rather than a drawer that
    // opened.
    //
    // Both are always in the scene and they cross-fade, sliding a little in
    // the direction of travel: the panel leaves to the left and the group
    // arrives from the right, the way a drill-down reads everywhere. The pill's
    // own height eases to whichever is showing, so the island morphs around
    // them (R-C2) — which is why this is a *step* function of state and never
    // a readback of either layer's animated geometry (DI-004, DI-020).
    readonly property bool detailOpen: ControlService.groupOpen

    readonly property real panelHeight:
        Config.controlHeaderHeight + Config.controlHeaderGap
        + root.togglesHeight + root.sectionGap
        + root.slidersHeight + root.menuHeight

    implicitWidth: Config.controlWidth
    implicitHeight: root.detailOpen ? groupView.implicitHeight : root.panelHeight

    width: root.implicitWidth
    height: root.implicitHeight

    // What the keyboard ring will find in here, as one value that changes
    // whenever the set does.
    //
    // Three moving parts. The device lists: expanding one adds its rows to the
    // middle of the ring, collapsing it takes them away, and a device
    // appearing or disappearing rebuilds the Repeater — which *destroys* the
    // row items the ring is holding references to. The power row: it expands
    // six action buttons into the panel and collapses them out again. And an
    // action's options, which do the same thing under the grid — and swap one
    // group's buttons for another's when a second tile is opened, destroying
    // the first group's items in the process.
    //
    // The toggle grid is deliberately *not* in here, and that is the whole
    // gain of the ring walking every tile rather than only the page showing:
    // paging changes nothing about what the ring can reach, so it no longer
    // rebuilds the ring under the user mid-gesture. The page follows the ring
    // instead — see keyboardReveal.
    //
    // IslandModule watches this and re-walks, the same way it watches
    // MenuView's rows, because a ring target that is neither null nor alive
    // draws a zero-size box with a NaN radius.
    readonly property var ringContents:
        [ControlService.menu, root.detailOpen]
            .concat(outputs.rows, inputs.rows, groupView.ringContents)

    // ---- which device list is open --------------------------------------
    //
    // A list for hardware that is not there cannot open, so the hardware test
    // is folded in here once rather than at each of the three places that ask
    readonly property bool outputMenuOpen:
        root.hasOutput && ControlService.outputMenuOpen

    readonly property bool inputMenuOpen:
        root.hasInput && ControlService.inputMenuOpen

    // ---- tile status lines ----------------------------------------------

    readonly property string wifiStatus: {
        if (!root.wifiPresent)
            return "No adapter";
        if (!NetworkService.wifiEnabled)
            return "Off";
        if (NetworkService.activeSsid !== "")
            return NetworkService.activeSsid;
        return "Not connected";
    }

    readonly property string bluetoothStatus: {
        if (!root.bluetoothPresent)
            return "No adapter";
        if (!BluetoothService.enabled)
            return "Off";

        const devices = BluetoothService.connectedDevices;
        if (devices.length === 0)
            return "On";

        // One device is worth naming — it is almost always a headset, and the
        // name is the useful fact. Several are worth counting, because three
        // truncated names in an 11px line say less than "3 devices".
        if (devices.length === 1)
            return String(devices[0].deviceName || devices[0].name || "1 device");

        return devices.length + " devices";
    }

    // The hotspot needs a Wi-Fi interface to run on, and nmcli needs a name
    // for it — so "available" is "we resolved an interface", which is also
    // exactly the condition under which the nmcli call is worth making
    readonly property bool hotspotAvailable:
        root.wifiPresent && NetworkService.hotspotDevice !== ""

    readonly property string hotspotStatus: {
        if (!root.hotspotAvailable)
            return "No adapter";
        return NetworkService.hotspotActive ? "On" : "Off";
    }

    readonly property string airplaneStatus: {
        if (!RadioService.available)
            return "No radios";
        return RadioService.active ? "On" : "Off";
    }

    // The moved toggles' status lines.
    //
    // Each says the one thing a lit circle could not: what the setting is
    // currently doing, or — when the tile is not interactive — which of
    // several reasons it cannot be. That is the whole gain of a tile over the
    // bare circle these were in the actions row, so a bare "Off" where
    // something more specific is available is a wasted line.

    readonly property string nightLightStatus: {
        if (!ToolsService.has("hyprsunset"))
            return "Unavailable";
        return TogglesService.nightLight
            ? TogglesService.nightLightTemperature + "K" : "Off";
    }

    readonly property string alwaysAwakeStatus: {
        if (!ToolsService.has("systemd-inhibit"))
            return "Unavailable";
        return TogglesService.alwaysAwake ? "On" : "Off";
    }

    // The four reasons Tailscale cannot be used, then what it is doing.
    //
    // Shorter than the catalogue node's tooltip on purpose: that one has a
    // whole row's width and says the tailnet name, the peer count and the exit
    // node at once, where this is an 11px line that elides. So it picks the
    // single most useful fact — the peers, which is what tells a connection
    // that works apart from one that merely says Running.
    readonly property string tailscaleStatus: {
        if (!ToolsService.has("tailscale"))
            return "Not installed";
        if (!TailscaleService.available)
            return "Daemon not running";
        if (TailscaleService.needsLogin)
            return "Not logged in";
        if (TailscaleService.denied)
            return "Operator not set";
        if (TailscaleService.pending)
            return "…";
        if (!TailscaleService.connected)
            return "Off";

        if (TailscaleService.exitNode !== "")
            return "via " + TailscaleService.exitNode;

        return TailscaleService.peersOnline + " peers";
    }

    // ---- picking a device ------------------------------------------------
    //
    // Sets the default, then leaves the list up for a moment so the tick is
    // visibly on the row that was clicked before it goes. ControlService owns
    // that delay, because a view can be unloaded and a pending close must not
    // be.
    function pickOutput(node) {
        IslandService.interact();
        AudioDevicesService.setDefaultOutput(node);
        ControlService.picked();
    }

    function pickInput(node) {
        IslandService.interact();
        AudioDevicesService.setDefaultInput(node);
        ControlService.picked();
    }

    // Whether a point in this view's coordinates is inside the device list
    // that is expanded. A tap that is not counts as an outside click and
    // closes it.
    //
    // Measured imperatively at tap time rather than bound, because
    // `mapToItem()` is not reactive (agent guide §6 pitfall 8) — which is
    // exactly right here: the only moment the answer matters is the moment a
    // tap arrives, and then it is current.
    function insideOpenInline(point): bool {
        const list = root.outputMenuOpen ? outputs
            : root.inputMenuOpen ? inputs : null;

        return list !== null && root.insideItem(point, list);
    }

    function insideItem(point, item): bool {
        const area = item.mapToItem(root, 0, 0, item.width, item.height);
        return point.x >= area.x && point.x <= area.x + area.width
            && point.y >= area.y && point.y <= area.y + area.height;
    }

    // Clicks on the panel's own background are content, not empty island
    // space: without this they fall through to the island's handler below the
    // pill, which dismisses the island (DI-036). Same guard StatusView,
    // LauncherView and MenuView use.
    //
    // It is also this surface's "outside click" for whatever it has expanded. A
    // `TapHandler` takes a passive grab and so fires *alongside* whatever is
    // above it, which is what makes that work at all: a click on a slider both
    // works the slider and dismisses a list belonging to the other one, where
    // a `MouseArea` — which only sees presses nothing above it accepted —
    // would leave the other's list open.
    //
    // The cost of firing alongside everything is that it also fires on a tap
    // on a device row, and closing the list there would throw away the whole
    // point of the pick delay: the tick moves to the row that was clicked, and
    // a list that vanished on the same frame would never show that it had. So
    // a tap inside the open list is not an outside click, and is left to the
    // row — whose own handler sets the default and schedules the close.
    //
    // Deliberately a geometric test and not a reliance on grab ordering: which
    // of a passive-grabbing handler and an overlapping MouseArea wins is
    // exactly the kind of thing this codebase has been bitten by twice
    // (DI-006, DI-008), and this way the answer does not depend on it.
    TapHandler {
        gesturePolicy: TapHandler.ReleaseWithinBounds

        onTapped: point => {
            IslandService.interact();

            // The second level fills the panel, so there is no "outside" in
            // here to click: leaving a group is Escape, Backspace or a right
            // click on the backdrop, like leaving any other island surface.
            if (root.detailOpen)
                return;

            if (point && root.insideOpenInline(point.position))
                return;

            ControlService.closeInline();
        }
    }

    Column {
        id: stack

        anchors.top: parent.top

        width: parent.width
        spacing: root.sectionGap

        // The first level, sliding out to the left as a group takes over.
        // Anchored top-only on purpose: `x` is animated, and a left/right
        // anchor would pin it.
        opacity: root.detailOpen ? 0 : 1
        x: root.detailOpen ? -Config.controlLevelSlide : 0
        visible: stack.opacity > 0.001

        Behavior on opacity {
            NumberAnimation { duration: Config.durationStandard; easing.type: Config.easingStandard }
        }

        Behavior on x {
            NumberAnimation { duration: Config.durationStandard; easing.type: Config.easingStandard }
        }

        // The power button and the grid are one group, so the gap between
        // them is the tile gap rather than the section gap: the button is not
        // a setting, but it belongs to the settings half of the panel. The
        // section gap then separates that whole half from the sliders.
        Column {
            anchors.left: parent.left
            anchors.right: parent.right

            spacing: Config.controlHeaderGap

            // ---- the header ----------------------------------------------
            //
            // Where the grid is, on the left; the power button on the right.
            // No title: the panel is reached by clicking the island and there
            // is only one of it, so a word saying "Quick settings" would be a
            // label on the only thing it could be.
            Item {
                anchors.left: parent.left
                anchors.right: parent.right

                height: Config.controlHeaderHeight

                // One dot per grid, the current one solid.
                //
                // Not clickable, deliberately: at 5px it would be a target
                // nobody could hit, and the wheel over the grid is the gesture
                // that moves it. It is a readout, and the only one the panel
                // has — without it a grid that scrolls looks exactly like a
                // grid that happens to be cut off.
                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter

                    visible: root.togglesScrollable
                    spacing: Config.controlPageDotSpacing

                    Repeater {
                        model: root.pageCount

                        Rectangle {
                            required property int index

                            anchors.verticalCenter: parent.verticalCenter

                            width: Config.controlPageDotSize
                            height: Config.controlPageDotSize
                            radius: width / 2

                            color: index === root.togglePage
                                ? Config.foregroundColor
                                : Qt.alpha(Config.foregroundColor, 0.25)

                            Behavior on color {
                                ColorAnimation {
                                    duration: Config.durationQuick
                                    easing.type: Config.easingStandard
                                }
                            }
                        }
                    }
                }

                // Expands the power actions *inside this panel*, rather than
                // taking the island to the actions view.
                //
                // Which is the whole point: the island's power actions are the
                // catalogue's own Power group, and the control centre is where
                // a person goes to turn the machine off — so the group is drawn
                // here by the same ActionRow the actions view uses, holds and
                // all. Nothing is copied: `ActionsService.node("power").nodes`
                // is the same six nodes, and ActionRow was already written to
                // be handed a list by "any other surface that wants a strip of
                // actions".
                IconButton {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter

                    width: Config.controlHeaderButtonSize
                    height: Config.controlHeaderButtonSize

                    icon: "power"
                    iconSize: Config.controlHeaderGlyphSize
                    buttonColor: ControlService.group === "power"
                        ? Qt.alpha(Config.dangerColor, 0.45)
                        : Qt.alpha(Config.foregroundColor, 0.15)
                    hoverColor: Qt.alpha(Config.dangerColor, 0.45)

                    // The catalogue's Power group, opened as its own view like
                    // any other group — the one piece of chrome in this panel
                    // that is a way *in* rather than a control.
                    onClicked: ControlService.toggleGroup("power")

                    Tooltip { text: "Power" }
                }
            }

            // ---- the toggle grid ----------------------------------------------
            //
            // Two columns, three rows on screen, and the rest a page sideways:
            // every quick toggle the shell has lives here now, where a person
            // goes looking for a setting. They used to be a row of bare circles
            // in the actions view, which could say a glyph was lit and nothing
            // else — a tile says what the control is called and what it is
            // currently doing.
            //
            // **Paging is horizontal**, and that is the point of it being
            // paging at all. The position indicator is a row of dots, so the
            // motion has to be along the same axis the dots are: a grid that
            // slid upwards under a row of dots left the dots describing an axis
            // nothing moved on. One wheel notch is one whole grid, which is
            // what gives the dots something to count — a notch per row read as
            // a scroll with nowhere to stop. A touchpad has no notches, so a
            // page there is a fixed distance of travel instead (WheelStepper,
            // and `Config.scrollPageStepPixels`).
            //
            // Tiles are placed by arithmetic from a slot number rather than
            // wrapped in per-row or per-page containers. A slot's page, column
            // and row are `slot / 6`, `slot % 2` and so on — all a fixed grid
            // needs — and it means adding a toggle is appending one tile with
            // the next number, not restructuring the markup around it.
            //
            // Each cell's width is plainly half the panel minus the gap, for
            // the reason the old 2x2 was written as Rows: the status lines
            // elide against that width, and a layout that negotiated its own
            // columns would let a long SSID widen one column and narrow the
            // other.
            Item {
                id: toggles

                anchors.left: parent.left
                anchors.right: parent.right

                height: Config.controlTogglesHeight

                // The pages that are not on screen are off to either side, so
                // this has to clip — and now that the tiles are no longer
                // hidden a page at a time (see keyboardReveal) the clip is the
                // only thing keeping them out of the frame. What keeps them
                // out of the pointer's reach is that they are a whole panel
                // width away and so outside the window's input mask.
                clip: true

                readonly property real cellWidth:
                    (toggles.width - Config.controlTileGap) / 2

                // The strip of pages, slid sideways. One page per screenful,
                // laid end to end with a gap so the next page's first column
                // cannot peek in at the edge mid-slide.
                Item {
                    id: pages

                    width: toggles.width
                    height: toggles.height

                    x: -root.togglePage * root.pageStride

                    // The animation the paging needed. Same duration and
                    // easing as the pill's own height, so a page change inside
                    // the panel moves at the rate the panel itself moves —
                    // nothing here resizes the island, but two different
                    // speeds for two motions in the same surface read as two
                    // unrelated events.
                    Behavior on x {
                        NumberAnimation {
                            duration: Config.durationStandard
                            easing.type: Config.easingStandard
                        }
                    }

                    ControlToggle {
                        x: root.slotX(0); y: root.slotY(0)
                        width: toggles.cellWidth

                        icon: "wifi"
                        offIcon: "wifi-off"
                        label: "Wi-Fi"
                        status: root.wifiStatus
                        active: NetworkService.wifiEnabled
                        interactive: root.wifiPresent

                        // Routed through RadioService rather than
                        // NetworkService: switching a radio *on* is also the
                        // gesture that cancels airplane mode, and that rule
                        // belongs to whoever performs the gesture.
                        onActivated: RadioService.toggleWifi()
                    }

                    ControlToggle {
                        x: root.slotX(1); y: root.slotY(1)
                        width: toggles.cellWidth

                        icon: "bluetooth"
                        offIcon: "bluetooth-off"
                        label: "Bluetooth"
                        status: root.bluetoothStatus
                        active: BluetoothService.enabled
                        interactive: root.bluetoothPresent

                        onActivated: RadioService.toggleBluetooth()
                    }

                    ControlToggle {
                        x: root.slotX(2); y: root.slotY(2)
                        width: toggles.cellWidth

                        // No "off" variant of this glyph exists in the icon
                        // set, and none is needed: the circle's fill carries
                        // on/off for every tile, and the crossed-out Wi-Fi and
                        // Bluetooth glyphs are an extra rather than the only
                        // signal.
                        icon: "radio-tower"
                        label: "Hotspot"
                        status: root.hotspotStatus
                        active: NetworkService.hotspotActive
                        interactive: root.hotspotAvailable

                        onActivated: NetworkService.toggleHotspot()
                    }

                    ControlToggle {
                        x: root.slotX(3); y: root.slotY(3)
                        width: toggles.cellWidth

                        icon: "plane"
                        label: "Airplane"
                        status: root.airplaneStatus
                        active: RadioService.active
                        interactive: RadioService.available

                        // The warning accent rather than the island's usual
                        // active white: airplane mode is the one toggle here
                        // that switches *other* controls off, and that is
                        // worth distinguishing from a radio simply being on.
                        activeColor: Config.amberColor

                        onActivated: RadioService.toggle()
                    }

                    ControlToggle {
                        x: root.slotX(4); y: root.slotY(4)
                        width: toggles.cellWidth

                        icon: "moon"
                        label: "Do not disturb"
                        status: NotificationService.dnd ? "On" : "Off"
                        active: NotificationService.dnd

                        onActivated: NotificationService.dnd = !NotificationService.dnd
                    }

                    ControlToggle {
                        x: root.slotX(5); y: root.slotY(5)
                        width: toggles.cellWidth

                        icon: "sunset"
                        label: "Night light"
                        status: root.nightLightStatus
                        active: TogglesService.nightLight
                        interactive: ToolsService.has("hyprsunset")

                        onActivated: TogglesService.toggleNightLight()
                    }

                    ControlToggle {
                        x: root.slotX(6); y: root.slotY(6)
                        width: toggles.cellWidth

                        icon: "coffee"
                        label: "Always awake"
                        status: root.alwaysAwakeStatus
                        active: TogglesService.alwaysAwake
                        interactive: ToolsService.has("systemd-inhibit")

                        onActivated: TogglesService.toggleAlwaysAwake()
                    }

                    // The one tile that is not a boolean. It cycles the three
                    // profiles rather than opening a submenu, because a tile
                    // already has a line to say which one is current — which is
                    // the thing the actions row could not do, and why the
                    // profile needed a submenu there.
                    ControlToggle {
                        x: root.slotX(7); y: root.slotY(7)
                        width: toggles.cellWidth

                        icon: root.powerProfileIcon
                        label: "Power mode"
                        status: TogglesService.powerProfileName

                        // Lit when the profile is *not* balanced: balanced is
                        // the resting default, so the circle says "you have
                        // moved this deliberately" rather than "a profile is
                        // set", which is always true and therefore says
                        // nothing.
                        active: TogglesService.powerProfile !== "balanced"

                        onActivated: root.cyclePowerProfile()
                    }

                    ControlToggle {
                        x: root.slotX(8); y: root.slotY(8)
                        width: toggles.cellWidth

                        icon: "tailscale"
                        label: "Tailscale"
                        status: root.tailscaleStatus
                        active: TailscaleService.connected

                        // Three different reasons it cannot be clicked, and
                        // the status line names which: no daemon, nobody
                        // logged in, or this user is not the operator
                        // tailscaled takes orders from.
                        interactive: TailscaleService.available
                            && !TailscaleService.needsLogin
                            && !TailscaleService.denied

                        onActivated: TailscaleService.toggle()
                    }

                    ControlToggle {
                        x: root.slotX(9); y: root.slotY(9)
                        width: toggles.cellWidth

                        icon: "keyboard"
                        label: "Kanata"
                        status: KanataService.pending ? "…"
                            : KanataService.active ? "On" : "Off"
                        active: KanataService.active

                        onActivated: KanataService.toggle()
                    }

                    // Only ever changes the shared state. The mode alert
                    // watches that state, so a toggle from Steam or from the
                    // IPC pops the same card as a click here.
                    ControlToggle {
                        x: root.slotX(10); y: root.slotY(10)
                        width: toggles.cellWidth

                        icon: "gamepad"
                        label: "Gaming mode"
                        status: GamingModeService.active ? "On" : "Off"
                        active: GamingModeService.active

                        onActivated: GamingModeService.toggle()
                    }

                    // ---- the actions ---------------------------------------
                    //
                    // The island had a view of its own for these: one row of
                    // bare circles, reached by scrolling past the workspaces.
                    // They are tiles now, in the panel a person already opens
                    // to change something — because every one of them has a
                    // state or a choice worth naming and a circle could only
                    // be lit or not, which is the same argument that moved the
                    // quick toggles here, applied to the other half of the
                    // catalogue.
                    //
                    // The ones with options behind them say so with a chevron
                    // and expand a strip under the grid (see groupStrip); the
                    // rest simply do their thing. Nothing here names a
                    // command: a tile either calls the service that owns the
                    // state or runs the catalogue node by id.

                    // A choice of three, cycled, exactly like the power mode
                    // tile above — and for the same reason it stopped being a
                    // submenu: a status line can name which of the three is on,
                    // which is the one thing a row of three circles could not
                    // do without being three circles.
                    ControlToggle {
                        x: root.slotX(11); y: root.slotY(11)
                        width: toggles.cellWidth

                        icon: ThemeService.current !== null
                            ? ThemeService.current.icon : "sun-moon"
                        label: "Theme"
                        status: ThemeService.themeName

                        // Lit for a light theme rather than for "a theme is
                        // set", which is always true: dark is the island's own
                        // resting look, so the circle says "this machine is not
                        // wearing it".
                        active: !ThemeService.dark

                        onActivated: ThemeService.nextTheme()
                    }

                    // A screenshot is a choice of three one-shots plus a timer,
                    // so this tile is the way *into* them rather than a button
                    // that takes one: there is no mode here to default to, and
                    // inventing one would have the tile and the catalogue
                    // disagreeing about what a screenshot is.
                    ControlToggle {
                        x: root.slotX(12); y: root.slotY(12)
                        width: toggles.cellWidth

                        // The group whose options this tile owns, declared here
                        // so the panel can find the tile from the group as
                        // well as the group from the tile (see
                        // revealGroupOwner).
                        property string group: "capture.screenshot"

                        icon: "camera"
                        label: "Screenshot"
                        status: root.screenshotStatus
                        interactive: ToolsService.has("grim")

                        hasMore: true
                        expanded: ControlService.group === group

                        onActivated: ControlService.toggleGroup(group)
                        onOptions: ControlService.toggleGroup(group)
                    }

                    // The recording, where the tile *is* the start/stop: that
                    // is the thing you reach for, and the mode, the timer, the
                    // microphone and the webcam are settings behind it. A
                    // running recording is a red square on a lit circle, which
                    // is what a stop button looks like everywhere else.
                    ControlToggle {
                        x: root.slotX(13); y: root.slotY(13)
                        width: toggles.cellWidth

                        // The group whose options this tile owns, declared here
                        // so the panel can find the tile from the group as
                        // well as the group from the tile (see
                        // revealGroupOwner).
                        property string group: "capture.video"

                        icon: RecorderService.screenRecording ? "square" : "video"
                        label: "Record screen"
                        status: root.videoStatus
                        active: RecorderService.screenRecording
                        activeColor: Config.dangerColor
                        interactive: ToolsService.has("wf-recorder")

                        hasMore: true
                        expanded: ControlService.group === group

                        onActivated: RecorderService.toggleVideo()
                        onOptions: ControlService.toggleGroup(group)
                    }

                    // Audio on its own, because it records the default input
                    // and not the screen — and its options strip is where
                    // pausing lives, which a screen recording has no equivalent
                    // of.
                    ControlToggle {
                        x: root.slotX(14); y: root.slotY(14)
                        width: toggles.cellWidth

                        // The group whose options this tile owns, declared here
                        // so the panel can find the tile from the group as
                        // well as the group from the tile (see
                        // revealGroupOwner).
                        property string group: "audio"

                        icon: RecorderService.audioRecording ? "square" : "mic"
                        label: "Record audio"
                        status: root.audioStatus
                        active: RecorderService.audioRecording
                        activeColor: Config.dangerColor
                        interactive: ToolsService.has("pw-record")

                        hasMore: true
                        expanded: ControlService.group === group

                        onActivated: {
                            if (RecorderService.audioRecording)
                                RecorderService.stopAudio();
                            else
                                RecorderService.startAudio();
                        }

                        onOptions: ControlService.toggleGroup(group)
                    }

                    // One thing, once. Run by id rather than by repeating the
                    // command here, which is the catalogue's whole point: the
                    // hyprpicker invocation is written down in exactly one
                    // place.
                    ControlToggle {
                        x: root.slotX(15); y: root.slotY(15)
                        width: toggles.cellWidth

                        icon: "pipette"
                        label: "Colour picker"
                        status: ToolsService.has("hyprpicker")
                            ? "To clipboard" : "Not installed"
                        interactive: ToolsService.has("hyprpicker")

                        onActivated: ActionsService.run("capture.picker")
                    }

                    // Dictation holds the island open on its own view while it
                    // runs, so the tile is a start/stop like the recordings —
                    // and that view is the one place a transcript can appear.
                    ControlToggle {
                        x: root.slotX(16); y: root.slotY(16)
                        width: toggles.cellWidth

                        icon: IslandService.heldOpen ? "square" : "speech"
                        label: "Speech to text"
                        status: IslandService.heldOpen
                            ? "Listening…" : "Dictate text"
                        active: IslandService.heldOpen

                        onActivated: ActionsService.run("speech")
                    }

                    // The two input placeholders, last because they are the
                    // only tiles here that cannot do anything yet — which is
                    // also why they are worth a tile at all. On the actions row
                    // they were two circles that looked live and did nothing;
                    // a tile can *say* that nothing is applying the flag.
                    //
                    // Applying them means naming Hyprland input devices
                    // (`hyprctl keyword device:<name>:enabled`), and the device
                    // list is per-machine. The flags are real state with their
                    // own IPC, so these start working the moment something
                    // consumes them.
                    ControlToggle {
                        x: root.slotX(17); y: root.slotY(17)
                        width: toggles.cellWidth

                        icon: "touchpad"
                        label: "Touchpad"
                        status: "No backend yet"
                        active: InputDevicesService.touchpad
                        interactive: false

                        onActivated: InputDevicesService.touchpad = !InputDevicesService.touchpad
                    }

                    ControlToggle {
                        x: root.slotX(18); y: root.slotY(18)
                        width: toggles.cellWidth

                        icon: "monitor"
                        label: "Screen input"
                        status: "No backend yet"
                        active: InputDevicesService.screenInput
                        interactive: false

                        onActivated: InputDevicesService.screenInput = !InputDevicesService.screenInput
                    }
                }

                // The wheel, over the grid only, and one notch is one page.
                //
                // `Qt.NoButton` keeps this to the wheel, so a tile's own click
                // still reaches it through this area — and declaring it after
                // the pages puts it above them, which is where a wheel handler
                // has to be to see the event at all.
                //
                // The sliders below take the wheel for their own level, and
                // that is why this is scoped to the grid's bounds rather than
                // the panel's: a wheel over the panel would otherwise have to
                // decide between paging settings and changing the volume.
                MouseArea {
                    anchors.fill: parent

                    acceptedButtons: Qt.NoButton
                    enabled: root.togglesScrollable

                    // It carries `clicked` like any MouseArea, so without this
                    // the ring would collect it as one target the size of the
                    // whole grid, sitting between the tiles and the sliders —
                    // the icon menu's wheel catcher and the media card's seek
                    // track opt out the same way. `enabled: false` would not
                    // be enough: the ring walks on `visible` (DI-008).
                    property bool keyboardSkip: true

                    // One page per `scrollPageStepPixels` of touchpad travel,
                    // or per notch on a wheel. Acting once per wheel *event*
                    // is what made this unusable on a touchpad: a swipe is
                    // dozens of small pixel deltas, so one gesture paged
                    // straight to the far end of the grid and back.
                    onWheel: wheel => stepper.take(wheel)

                    WheelStepper {
                        id: stepper

                        stepPixels: Config.scrollPageStepPixels

                        // The grid pages sideways, so a two-finger horizontal
                        // swipe — the gesture that most looks like it should
                        // turn a page — turns one.
                        horizontal: true

                        onStepped: direction => {
                            IslandService.interact();
                            ControlService.scrollToggles(direction, root.maxPage);
                        }
                    }
                }
            }
        }

        // ---- the sliders -------------------------------------------------
        //
        // One bare pill each. A slider that has a device list is wrapped with
        // it in a group of its own, so the list sits flush under the slider it
        // belongs to while the gap between *sliders* stays uniform.
        Column {
            anchors.left: parent.left
            anchors.right: parent.right

            spacing: Config.controlSliderSpacing

            // Brightness, on its own. No device list: a backlight has no
            // alternatives to offer, so a right click here deliberately does
            // nothing rather than opening an empty one.
            //
            // It had night light beside it until the grid above grew room for
            // everything. Keeping both would have been two controls for one
            // bool — and the tile is the better of the two, because it can say
            // what the warm temperature is and whether hyprsunset is even
            // installed, where a bare circle could only be lit or not.
            Item {
                anchors.left: parent.left
                anchors.right: parent.right

                visible: root.hasBacklight
                height: Config.controlSliderHeight

                ControlSlider {
                    anchors.fill: parent

                    value: BacklightService.level
                    icon: root.brightnessIcon()

                    onMoved: level => BacklightService.setLevel(level)
                }
            }

            // Volume, with its output list
            Column {
                anchors.left: parent.left
                anchors.right: parent.right

                visible: root.hasOutput
                spacing: 0

                Item {
                    anchors.left: parent.left
                    anchors.right: parent.right

                    height: Config.controlSliderHeight

                    ControlSlider {
                        anchors.left: parent.left
                        anchors.right: outputMute.left
                        anchors.rightMargin: Config.controlSideGap
                        anchors.verticalCenter: parent.verticalCenter

                        // The slider's travel is 0..100%, not 0..maxLevel.
                        // Pipewire lets a node be driven to 150% and the OSD
                        // shows that, but a slider whose full travel was 150%
                        // would make 100% — the value that matters — an
                        // unmarked point two thirds of the way along it.
                        value: VolumeService.sinkVolume
                        icon: root.volumeIcon()

                        // Muted dims it but leaves it adjustable: a muted
                        // sink's level is still a real setting, and the mute
                        // is its own control now. A sink that cannot report a
                        // level at all is a different matter — it dims *and*
                        // stops taking input, but stays, so the output list it
                        // opens on a right click is still reachable.
                        dimmed: VolumeService.sinkMuted || !root.sinkLive
                        interactive: root.sinkLive

                        hasMenu: true
                        menuOpen: root.outputMenuOpen

                        onMoved: level => VolumeService.setVolume(level)
                        onMenuRequested: {
                            IslandService.interact();
                            ControlService.toggleMenu("output");
                        }
                    }

                    // Output mute. Active means muted — the button is lit when
                    // the mute is *engaged*, which is what a mute control
                    // means by on. (The grid's tiles read the other way round,
                    // because there "on" is the radio being up; these are
                    // different questions and each is lit for its own answer.)
                    ToggleButton {
                        id: outputMute

                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter

                        width: Config.controlSideToggleSize
                        height: Config.controlSideToggleSize

                        icon: VolumeService.sinkMuted ? "volume-x" : "volume-2"
                        iconSize: Config.controlSideToggleGlyphSize
                        active: VolumeService.sinkMuted
                        interactive: root.sinkLive

                        onClicked: {
                            IslandService.interact();
                            VolumeService.toggleMuted();
                        }

                        Tooltip {
                            text: VolumeService.sinkMuted ? "Unmute output" : "Mute output"
                        }
                    }
                }

                // Expands under the volume slider, pushing the microphone
                // slider below it down. It owns its own collapse, so the only
                // thing said here is which state it follows.
                ControlDeviceList {
                    id: outputs

                    anchors.left: parent.left
                    anchors.right: parent.right

                    open: root.outputMenuOpen
                    devices: AudioDevicesService.outputs
                    current: AudioDevicesService.defaultOutput

                    onPicked: node => root.pickOutput(node)
                }
            }

            // Microphone input, with its input list
            Column {
                anchors.left: parent.left
                anchors.right: parent.right

                visible: root.hasInput
                spacing: 0

                Item {
                    anchors.left: parent.left
                    anchors.right: parent.right

                    height: Config.controlSliderHeight

                    ControlSlider {
                        anchors.left: parent.left
                        anchors.right: micMute.left
                        anchors.rightMargin: Config.controlSideGap
                        anchors.verticalCenter: parent.verticalCenter

                        value: VolumeService.sourceVolume
                        icon: !root.sourceLive || VolumeService.sourceMuted
                            ? "mic-off" : "mic"

                        // Muted dims the slider, so "this is not picking
                        // anything up" is visible without the control being
                        // taken away — the gain is still a real setting while
                        // muted, and the mute is the button beside it.
                        //
                        // A source that cannot report a level at all also
                        // dims, and additionally stops taking input: a drag
                        // that moved nothing was the thing to avoid. It stays
                        // on screen though, and its right click still opens
                        // the input list, because picking another device is
                        // exactly the way out of that state.
                        dimmed: VolumeService.sourceMuted || !root.sourceLive
                        interactive: root.sourceLive

                        hasMenu: true
                        menuOpen: root.inputMenuOpen

                        onMoved: level => VolumeService.setSourceVolume(level)
                        onMenuRequested: {
                            IslandService.interact();
                            ControlService.toggleMenu("input");
                        }
                    }

                    // Mic mute, moved here out of the 2x2 grid. It is the same
                    // device as the slider it sits beside, and the two are
                    // read together — "is the mic on, and how hot" is one
                    // question. The grid it left is the connectivity one, and
                    // the hotspot took the space.
                    ToggleButton {
                        id: micMute

                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter

                        width: Config.controlSideToggleSize
                        height: Config.controlSideToggleSize

                        icon: VolumeService.sourceMuted ? "mic-off" : "mic"
                        iconSize: Config.controlSideToggleGlyphSize
                        active: VolumeService.sourceMuted
                        interactive: root.sourceLive

                        onClicked: {
                            IslandService.interact();
                            VolumeService.toggleSourceMuted();
                        }

                        Tooltip {
                            text: VolumeService.sourceMuted ? "Unmute microphone" : "Mute microphone"
                        }
                    }
                }

                // Only one list can be open at a time, which
                // ControlService.menu makes true by construction rather than
                // by these two watching each other.
                ControlDeviceList {
                    id: inputs

                    anchors.left: parent.left
                    anchors.right: parent.right

                    open: root.inputMenuOpen
                    devices: AudioDevicesService.inputs
                    current: AudioDevicesService.defaultInput

                    onPicked: node => root.pickInput(node)
                }
            }
        }
    }

    // ---- level-dependent icons -------------------------------------------
    //
    // The same thresholds the volume and backlight OSDs use, so the glyph in
    // the knob and the glyph on the alert card never disagree about what a
    // level looks like.

    function volumeIcon(): string {
        if (!root.sinkLive || VolumeService.sinkMuted
                || VolumeService.sinkVolume <= 0)
            return "volume-x";
        return VolumeService.sinkVolume < 0.5 ? "volume-1" : "volume-2";
    }

    function brightnessIcon(): string {
        const level = BacklightService.level;
        if (level < 1 / 3)
            return "sun-dim";
        if (level < 2 / 3)
            return "sun-medium";
        return "sun";
    }

    // ---- the second level ------------------------------------------------
    //
    // One group of actions, arriving from the right as the panel leaves to the
    // left. It is in the scene with no group open (at zero opacity, taking no
    // input and contributing no height), rather than loaded and unloaded
    // around the panel: the pill's height has to be able to ease *to* it, and
    // a surface that does not exist yet has no height to ease to (R-C2).
    ControlGroupView {
        id: groupView

        anchors.top: parent.top

        opacity: root.detailOpen ? 1 : 0
        x: root.detailOpen ? 0 : Config.controlLevelSlide
        visible: groupView.opacity > 0.001

        Behavior on opacity {
            NumberAnimation { duration: Config.durationStandard; easing.type: Config.easingStandard }
        }

        Behavior on x {
            NumberAnimation { duration: Config.durationStandard; easing.type: Config.easingStandard }
        }
    }
}
