import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

// The control centre: quick settings and the shell's actions as a surface
// inside the island.
//
// An overlay view like the launcher and an icon's menu — out of the scroll
// cycle, entered deliberately (clicking the connectivity indicator), left
// through the island's back gesture — and panel-shaped while it is up.
//
// **Three parts, and only the middle one changes**: a header carrying the tab
// rail and the power button, then one of three pages, then the brightness,
// volume and microphone sliders.
//
// **The panel is as tall as the page it is showing.** Each page is exactly its
// own rows of tiles, so the sliders sit under the last row rather than under a
// row of nothing — three rows on Connect and System, four on Tools, and 56px
// of difference between them. The pill morphs between the two heights on its
// own duration, so changing tabs resizes the surface.
//
// That is a reversal, and the thing it gave up is worth naming: every page used
// to be a fixed `Config.controlPageHeight` precisely so that *nothing below the
// pager moved when the page changed*, which is still the clock panel's rule.
// The sliders do move now. What keeps it from being the bug that rule existed to
// prevent is that the height remains a **step function of which page is
// showing** (`pageHeight`) and the pill's own Behavior is what animates it —
// nothing reads an animated value back as a layout input (DI-004, DI-020).
//
// This file is the pager and the furniture. Each page is its own component and
// owns its own layout and its own status lines; the second level — one group of
// actions — is ControlGroupView.
//
// ---- what the panel is divided by, and why it changed twice ----------------
//
// **A page is a category of control, not a screenful of overflow.** Connect is
// what this machine talks to the outside with; System is what it does to
// itself; Tools is what you ask it to do. The rail names the one you are on, so
// a page is something you *aim at*.
//
// It took two attempts to get here and both are worth keeping written down,
// because each was right about something.
//
// The first put everything in one 2-column grid: nineteen tiles over three
// pages with a row of dots under them. A tile was the right shape for a setting
// — it says what the control is called *and what it is doing*, which a bare
// circle cannot — and the wrong one for an action: the five things reached for
// most often (a screenshot, the two recordings, the colour picker, dictation)
// sat on pages two and three, a scroll away from a panel that had just opened,
// and the dots could only say "second of three" about pages that differed by
// nothing but what had fitted.
//
// The second moved the actions into the header as six 28px circles. Always in
// the same place and never paged away, which fixed the hunting — and replaced it
// with a worse problem: a circle can say a glyph is lit and nothing else. Six
// indistinct monochrome discs whose only readout was a tooltip you had to go and
// hover; three of them with a second level hidden behind a right click nothing
// advertised; one a start/stop, one a way to another surface entirely. Four
// kinds of control wearing one shape, in the one strip of the panel with no room
// to explain itself.
//
// So: **two shapes, and a category per page.** A *setting* and an *action* are
// both a capsule tile (ControlToggle) — the tile says what a control is called
// and what it is doing, which is what a 28px circle could not — and they are
// told apart by the page they are on rather than by their shape. A *level* is a
// full-width slider, always on screen, with its own second control beside it
// (the mutes, and the night light). And **anything with a level behind it wears
// a chevron, which is a target**: a square around the tile's glyph, where the
// body acts and the chevron opens.
//
// The Tools page was a page of full-width rows for exactly one revision, and
// what it bought was a 190px status line — "Region, window or screen" in full.
// What it cost was more: one page in the panel with a layout of its own, a
// second row component beside the group rows it already had, and a shape that
// said "this is not a tile" about controls that behave exactly like tiles. The
// long readouts went to the tooltips, where a detail you read once belongs.
//
// Power is the one action that stayed in the header. It is pinned to the corner
// it has always been in, tinted in the danger accent, and opens the catalogue's
// own Power group as the second level: it is the only control here that can end
// the session, and it is reached for from every page.
//
// ---- state ----------------------------------------------------------------
//
// This view renders service state and owns none of it. The radios are
// NetworkService's and BluetoothService's, the audio levels and devices are
// VolumeService's and AudioDevicesService's, brightness is BacklightService's,
// and which page, which device list and which group are open is
// ControlService's. Every gesture here calls out to one of them, which is what
// makes the system the single source of truth: a keybind or another application
// moving a level moves this panel, because there is no local copy for the two
// to disagree about (and see DI-016 — a view can be unloaded, a session must
// not be).
Item {
    id: root

    // ---- metrics the slot publishes to the pill -------------------------
    readonly property real horizontalPadding: Config.controlPadding
    readonly property real verticalPadding: Config.controlPadding

    // ---- hardware presence ----------------------------------------------
    //
    // Missing hardware hides its *slider* rather than disabling it. A greyed
    // row still says "this machine can do this, but not now", which is a
    // different and wrong message on a desktop with no backlight or no
    // microphone — and a dead control the user can aim at is worse than one
    // that was never offered.
    //
    // The tiles are the exception, and that exception lives on the pages that
    // draw them: Wi-Fi and Bluetooth hold their page's shape and read "No
    // adapter" instead of vanishing, because a page that reflowed around a
    // missing adapter would move every tile after it.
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

    // ---- the pages -------------------------------------------------------
    //
    // Which one is showing, and how far along the strip that is.
    //
    // The page count comes from ControlService, which names them; the stride is
    // a page width plus a gap, so the page waiting off the right edge cannot
    // show a sliver of its first column while the strip is mid-slide.
    readonly property int page: ControlService.page
    readonly property int pageCount: ControlService.pageCount

    readonly property real pageStride: root.width + Config.controlPageGap

    // ---- how tall the page on screen is ----------------------------------
    //
    // **A step function of which page is showing**, and that is the whole of
    // what makes this safe. Each page is exactly as tall as its own rows of
    // tiles (see ControlTileGrid), so the panel ends under the last tile rather
    // than under a row of nothing — five tiles is three rows, seven is four,
    // and the panel is 56px shorter on Connect than on Tools.
    //
    // It is read off each page's `implicitHeight`, which is arithmetic on a
    // tile count, and *never* off the pager's animated `height` below. That
    // distinction is the one thing to keep if this is ever touched: this value
    // is the pill's layout input, it reaches the panel through the slot's
    // `contentHeight`, and the pill eases to it through its own unconditional
    // `Behavior on height`. Feeding it an animated value would have the pill
    // chasing a moving target — the morph taking half again as long and standing
    // still at one end of it, which is DI-004 exactly, and animating
    // `implicitHeight` here directly is DI-020 from the other side.
    //
    // The pager's box animates on the same duration and easing, started by the
    // same state change, so the two run in lockstep frame by frame — the same
    // arrangement ControlDeviceList and the pill already have.
    // The height the page being left behind had, so the pager's clip can stay
    // open to the taller of the two for the length of the slide. Captured on
    // the way out rather than derived, because by the time anything can react
    // to the page number it has already moved.
    onPageChanged: pager.outgoingHeight = pager.height

    readonly property real pageHeight: {
        switch (root.page) {
        case 0: return connectPage.implicitHeight;
        case 1: return systemPage.implicitHeight;
        case 2: return toolsPage.implicitHeight;
        }

        return 0;
    }

    // Where the strip currently sits. The island watches this to keep the
    // selection ring mapped to its control while the page slides underneath it:
    // mapToItem() is not reactive, so a target that moves needs something to
    // tell the ring to re-read it (see IslandModule.layoutTick).
    readonly property real pageOffset: strip.x

    // ---- the panel's own height -----------------------------------------
    //
    // Computed from state, deliberately, rather than read back off the Column
    // below — and this is the one thing in this file to understand before
    // changing it.
    //
    // `implicitHeight` is the pill's layout input: it reaches the panel through
    // the slot's `contentHeight` and the pill eases to it over
    // `durationStandard` through its own unconditional `Behavior on height`. So
    // it must be a *step* function of state. Reading it back off the Column
    // would make it a function of the device list's animated height, which is
    // the shape of DI-004 (a layout input derived from an animated value) and
    // the pill's Behavior would then be chasing a moving target: the morph would
    // take half again as long and stand still at one end of it. Animating
    // `implicitHeight` directly is DI-020, the same mistake from the other side.
    //
    // The list's own height animates on exactly the same duration and easing,
    // started by the same state change — so the two stay in lockstep frame by
    // frame. That is what makes the content below the list push down at
    // precisely the rate the panel grows: one apparent motion, nothing clipped
    // at the bottom edge on the way, and no second animation chasing the first.
    //
    // **Turning a page is not in this function at all**, and that is the point
    // of every page being one height: the pager is a fixed box, so the panel
    // does not morph when the rail is clicked and the sliders under it do not
    // move.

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
        outputs.targetHeight + inputs.targetHeight + warmth.targetHeight

    // The section gap only exists when there is something on both sides of it
    readonly property real sectionGap:
        root.sliderCount > 0 ? Config.controlSectionGap : 0

    // ---- the panel's two levels ------------------------------------------
    //
    // The first is the panel itself: header, page, sliders. The second is one
    // group of actions as a surface of its own (ControlGroupView) — entering one
    // replaces the first rather than expanding inside it, which is what makes a
    // group look like somewhere you went rather than a drawer that opened.
    //
    // Both are always in the scene and they cross-fade, sliding a little in the
    // direction of travel: the panel leaves to the left and the group arrives
    // from the right, the way a drill-down reads everywhere. The pill's own
    // height eases to whichever is showing, so the island morphs around them
    // (R-C2) — which is why this is a *step* function of state and never a
    // readback of either layer's animated geometry (DI-004, DI-020).
    // Which of the three second-level surfaces is showing. One slot
    // (`ControlService.group`), three surfaces that can be in it: an action
    // group, the Wi-Fi picker, the Bluetooth device list. The two pickers are
    // the ids with a sigil — see ControlService.wifiDetail for why they share
    // the slot rather than having a property of their own.
    readonly property bool detailOpen: ControlService.groupOpen

    readonly property bool groupShown:
        root.detailOpen && !ControlService.pickerOpen

    // The height of whichever one it is, and a *step function of state* like
    // everything else the pill's height is computed from: each surface's
    // `implicitHeight` is arithmetic on a row count, never a readback of its own
    // animated geometry (DI-004, DI-020).
    readonly property real detailHeight: ControlService.wifiDetailOpen
        ? wifiView.implicitHeight
        : ControlService.bluetoothDetailOpen
            ? bluetoothView.implicitHeight
            : groupView.implicitHeight

    // The one text field in this panel, which the island has to know about: it
    // reads this through `keyboardActive`, and without it the island would
    // conclude it had lost the keyboard while a passphrase was being typed and
    // start asserting Exclusive focus — which costs the pointer client-wide.
    // Exactly the launcher's problem, and the same answer.
    readonly property bool inputFocused: wifiView.inputFocused

    readonly property real panelHeight:
        Config.controlHeaderHeight + Config.controlHeaderGap
        + root.pageHeight + root.sectionGap
        + root.slidersHeight + root.menuHeight

    implicitWidth: Config.controlWidth
    implicitHeight: root.detailOpen ? root.detailHeight : root.panelHeight

    width: root.implicitWidth
    height: root.implicitHeight

    // ---- what the keyboard can reach --------------------------------------
    //
    // Arrow keys mean directions on screen in here, not steps along the order
    // the controls happen to be written in: the panel is a 2-column grid over
    // full-width sliders, and nothing else in the island is more obviously
    // two-dimensional. The island resolves them geometrically for any surface
    // that says so; see IslandModule.moveSpatial.
    readonly property bool keyboardSpatial: true

    // What the ring will find in here, as one value that changes whenever the
    // set does.
    //
    // Three moving parts. The page: every page is in the scene but only the one
    // showing is `visible`, and the walk reads `visible` (DI-008), so turning a
    // page swaps one page's controls for another's. The device lists: expanding
    // one adds its rows to the middle of the ring, collapsing it takes them
    // away, and a device appearing or disappearing rebuilds the Repeater —
    // which *destroys* the row items the ring is holding references to. And a
    // group as the second level, whose rows arrive and leave with it, and which
    // swaps one group's rows for another's when a second one is opened.
    //
    // The header's own two controls are *not* in here and do not need to be: the
    // rail's segments and the power button are in the scene from the moment the
    // panel is realised, and nothing creates or destroys one.
    //
    // **The ring walks only the page on screen**, and that is a simplification
    // the rail paid for. The old grid kept all fourteen tiles reachable and
    // *paged itself to follow the ring* (`keyboardReveal`, `keyboardRetarget`,
    // `keyboardPageStep`, and a slot number threaded through all three) because
    // its dots were not clickable: without that machinery seven settings had no
    // keyboard route at all. The rail is three ordinary targets in the ring, so
    // the keyboard reaches a page the same way the pointer does and the
    // machinery is gone rather than missed.
    //
    // IslandModule watches this and re-walks, the same way it watches MenuView's
    // rows, because a ring target that is neither null nor alive draws a
    // zero-size box with a NaN radius.
    readonly property var ringContents:
        [ControlService.menu, ControlService.pageName, root.detailOpen,
         ControlService.group]
            .concat(outputs.rows, inputs.rows, groupView.ringContents,
                    wifiView.ringContents, bluetoothView.ringContents)

    // ---- which device list is open --------------------------------------
    //
    // A list for hardware that is not there cannot open, so the hardware test
    // is folded in here once rather than at each of the three places that ask
    readonly property bool outputMenuOpen:
        root.hasOutput && ControlService.outputMenuOpen

    readonly property bool inputMenuOpen:
        root.hasInput && ControlService.inputMenuOpen

    // The warmth needs the daemon as well as the backlight: a slider that
    // cannot reach hyprsunset would expand under the brightness and move
    // nothing, which is the shape of control this panel keeps refusing to draw.
    // `nightLightAvailable` rather than `nightLightReady`: the warmth slider
    // opens whenever this machine *has* night light, not only while the daemon
    // happens to be answering. Setting a warmth with the effect off — or with
    // the daemon briefly gone — is the normal way to use it, since the request
    // is held and applied when there is something to apply it to.
    readonly property bool warmthMenuOpen: root.hasBacklight
        && TogglesService.nightLightAvailable && ControlService.warmthMenuOpen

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

    // Whether a point in this view's coordinates is inside the device list that
    // is expanded. A tap that is not counts as an outside click and closes it.
    //
    // Measured imperatively at tap time rather than bound, because
    // `mapToItem()` is not reactive (agent guide §6 pitfall 8) — which is
    // exactly right here: the only moment the answer matters is the moment a
    // tap arrives, and then it is current.
    function insideOpenInline(point): bool {
        const open = root.outputMenuOpen ? outputs
            : root.inputMenuOpen ? inputs
            : root.warmthMenuOpen ? warmth : null;

        return open !== null && root.insideItem(point, open);
    }

    function insideItem(point, item): bool {
        const area = item.mapToItem(root, 0, 0, item.width, item.height);
        return point.x >= area.x && point.x <= area.x + area.width
            && point.y >= area.y && point.y <= area.y + area.height;
    }

    // Whether a page is on screen: the current one, and every page while the
    // strip is mid-slide.
    //
    // All of them rather than the two the slide is actually between, because the
    // alternative reads `strip.x` — which changes every frame, so three
    // `visible` bindings would re-evaluate per frame for the length of the
    // slide. The pager clips, so a page that is shown but off the strip's window
    // draws nothing. Same trade the clock panel's pager makes.
    readonly property bool sliding: slide.running

    function pageShown(index: int): bool {
        return root.sliding || index === root.page;
    }

    // Clicks on the panel's own background are content, not empty island space:
    // without this they fall through to the island's handler below the pill,
    // which dismisses the island (DI-036). Same guard StatusView, LauncherView
    // and MenuView use.
    //
    // It is also this surface's "outside click" for whatever it has expanded. A
    // `TapHandler` takes a passive grab and so fires *alongside* whatever is
    // above it, which is what makes that work at all: a click on a slider both
    // works the slider and dismisses a list belonging to the other one, where a
    // `MouseArea` — which only sees presses nothing above it accepted — would
    // leave the other's list open.
    //
    // The cost of firing alongside everything is that it also fires on a tap on
    // a device row, and closing the list there would throw away the whole point
    // of the pick delay: the tick moves to the row that was clicked, and a list
    // that vanished on the same frame would never show that it had. So a tap
    // inside the open list is not an outside click, and is left to the row —
    // whose own handler sets the default and schedules the close.
    //
    // Deliberately a geometric test and not a reliance on grab ordering: which
    // of a passive-grabbing handler and an overlapping MouseArea wins is exactly
    // the kind of thing this codebase has been bitten by twice (DI-006, DI-008),
    // and this way the answer does not depend on it.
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

        // Out of the keyboard ring the moment a second level opens, rather than
        // when the fade finishes.
        //
        // `visible` has to stay on the opacity — the level is still on screen
        // while it slides away — and the ring walks on `visible` alone, so
        // without this opt-out the ring holds this level's fifteen controls for
        // the whole cross-fade and the selection sits on one of them. Measured:
        // Enter inside a freshly opened device list activated a control on the
        // page behind it, which from the front looks like Enter doing nothing.
        //
        // The ring's own opt-out, the one the media card's seek track uses —
        // see IslandModule.collectKeyboardItems.
        property bool keyboardSkip: root.detailOpen

        Behavior on opacity {
            NumberAnimation { duration: Config.durationStandard; easing.type: Config.easingStandard }
        }

        Behavior on x {
            NumberAnimation { duration: Config.durationStandard; easing.type: Config.easingStandard }
        }

        // The header and the page are one group, so the gap between them is the
        // tile gap rather than the section gap: the rail is not a control, but
        // it belongs to the page it names. The section gap then separates that
        // whole half of the panel from the sliders.
        Column {
            anchors.left: parent.left
            anchors.right: parent.right

            spacing: Config.controlHeaderGap

            // ---- the header ----------------------------------------------
            //
            // The tab rail on the left, power in the corner, and nothing in
            // between. No title: the panel is reached by clicking the island
            // and there is only one of it, so a word saying "Quick settings"
            // would be a label on the only thing it could be — and the rail
            // already says which part of it you are looking at, which is the
            // question a title could not answer.
            Item {
                anchors.left: parent.left
                anchors.right: parent.right

                height: Config.controlHeaderHeight

                ControlTabs {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                }

                // Power, pinned to the corner it has always been in.
                //
                // The catalogue's own Power group opens as the panel's second
                // level, drawn by the same ControlGroupView every other group
                // gets, holds and all. Nothing is copied:
                // `ActionsService.node("power").nodes` is the same six nodes.
                //
                // In the header rather than on the Tools page with the other
                // actions, and that is deliberate: it is the only control in
                // this panel that can end the session, it is reached for from
                // all three pages, and a row of its own among the capture tools
                // would have put "Shut down" one slip of the wrist from "Record
                // screen". The danger tint is the second half of the same point.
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

                    onClicked: ControlService.toggleGroup("power")

                    Tooltip { text: "Power · lock, suspend, reboot, shut down" }
                }
            }

            // ---- the pager -----------------------------------------------
            //
            // The three pages laid end to end and slid sideways as one strip,
            // which is the same mechanism the island's own view cycle uses one
            // level up — and for the same reason: the outgoing page leaves
            // through one edge while the incoming one arrives through the other,
            // so a change reads as movement along a line rather than as a
            // cross-fade between unrelated things.
            //
            // **Sideways rather than vertically, because the rail is
            // horizontal.** That is the same constraint the old page dots
            // imposed and the one thing about the old grid that carries over
            // unchanged: an indicator laid out along one axis cannot describe
            // motion along the other. (The clock panel's rail is a *column*, so
            // its pager slides vertically. Same rule, mirrored.)
            //
            // The box the pages slide through, as tall as the page on screen.
            //
            // Animated, unlike `root.pageHeight` which it follows: this is the
            // *clip*, and a clip that stepped would crop the outgoing page the
            // instant the page number changed — a four-row page would lose its
            // bottom row on the way out. Same duration and easing as the pill's
            // own height, so the surface and the window it is drawn in resize
            // together.
            //
            // `Math.max` with the outgoing height while the slide is running, so
            // the box is the taller of the two for the length of it: the clip
            // only closes once the short page is the one in it. Without that the
            // tall page is cropped as it leaves even with the animation, because
            // the height and the x reach their targets at the same rate.
            Item {
                id: pager

                anchors.left: parent.left
                anchors.right: parent.right

                height: root.sliding
                    ? Math.max(root.pageHeight, pager.outgoingHeight)
                    : root.pageHeight

                // The height the page being left behind had. Captured on the
                // change rather than bound, because the page number has already
                // moved by the time anything can react to it.
                property real outgoingHeight: 0

                Behavior on height {
                    NumberAnimation {
                        duration: Config.durationStandard
                        easing.type: Config.easingStandard
                    }
                }

                // The pages that are not on screen are off to either side, so
                // this has to clip. What keeps them out of the *pointer's* reach
                // is not the clip but the geometry: a page is a whole
                // `pageStride` from the next, so an off-page control sits
                // entirely outside the panel and so outside the window's
                // layer-shell input mask, which covers the pill and no more —
                // the compositor never delivers a point over one to this window.
                clip: true

                Item {
                    id: strip

                    width: pager.width

                    // The tallest page, not the pager's own (animating) height:
                    // the strip only has to *contain* its children, and sizing
                    // it to the box would clip the tall page to the short one's
                    // height while the box was still easing down to it.
                    height: Math.max(connectPage.implicitHeight,
                        Math.max(systemPage.implicitHeight,
                                 toolsPage.implicitHeight))

                    x: -root.page * root.pageStride

                    // Same duration and easing as the pill's own height, so a
                    // page change inside the panel moves at the rate the panel
                    // itself moves — nothing here resizes the island, but two
                    // different speeds for two motions in the same surface read
                    // as two unrelated events.
                    Behavior on x {
                        NumberAnimation {
                            id: slide

                            duration: Config.durationStandard
                            easing.type: Config.easingStandard
                        }
                    }

                    // Placed by arithmetic in a plain Item, *not* stacked by a
                    // Row: a positioner skips children that are not visible, and
                    // each page here is `visible` only while it is on screen —
                    // so a Row would pack the one page that was left at x 0 and
                    // the strip's offset would then push it out of the clip
                    // entirely. The clock panel's pager hit exactly this from
                    // the vertical side; see the note there.
                    //
                    // `visible` and not merely clipped, because that is what
                    // keeps the keyboard ring on the page the user is looking at
                    // (the walk reads `visible`, DI-008) and keeps two pages'
                    // worth of bindings idle while one is on screen.
                    // Each page is exactly as tall as its own tiles, and
                    // top-anchored in the strip, so a short page simply ends
                    // early instead of centring its rows in a taller box.
                    ControlConnectPage {
                        id: connectPage

                        x: 0
                        y: 0
                        width: strip.width
                        height: connectPage.implicitHeight
                        visible: root.pageShown(0)
                    }

                    ControlSystemPage {
                        id: systemPage

                        x: root.pageStride
                        y: 0
                        width: strip.width
                        height: systemPage.implicitHeight
                        visible: root.pageShown(1)
                    }

                    ControlToolsPage {
                        id: toolsPage

                        x: 2 * root.pageStride
                        y: 0
                        width: strip.width
                        height: toolsPage.implicitHeight
                        visible: root.pageShown(2)
                    }
                }

                // The wheel, over the pager only, and one gesture is one page.
                //
                // `Qt.NoButton` keeps this to the wheel, so a control's own
                // click still reaches it through this area — and declaring it
                // after the strip puts it above, which is where a wheel handler
                // has to be to see the event at all.
                //
                // The sliders below take the wheel for their own level, and that
                // is why this is scoped to the pager's bounds rather than the
                // panel's: a wheel over the panel would otherwise have to decide
                // between turning a page and changing the volume.
                MouseArea {
                    anchors.fill: parent

                    acceptedButtons: Qt.NoButton

                    // It carries `clicked` like any MouseArea, so without this
                    // the ring would collect it as one target the size of the
                    // whole pager, sitting between the page's controls and the
                    // sliders — the icon menu's wheel catcher and the media
                    // card's seek track opt out the same way. `enabled: false`
                    // would not be enough: the ring walks on `visible` (DI-008).
                    property bool keyboardSkip: true

                    // One page per `scrollPageStepPixels` of touchpad travel, or
                    // per notch on a wheel. Acting once per wheel *event* is
                    // what made the old grid unusable on a touchpad: a swipe is
                    // dozens of small pixel deltas, so one gesture paged
                    // straight to the far end and back.
                    onWheel: wheel => stepper.take(wheel)

                    WheelStepper {
                        id: stepper

                        stepPixels: Config.scrollPageStepPixels

                        // The pages run sideways, so a two-finger horizontal
                        // swipe — the gesture that most looks like it should
                        // turn a page — turns one.
                        horizontal: true

                        onStepped: direction => {
                            IslandService.interact();
                            ControlService.cyclePage(direction);
                        }
                    }
                }
            }
        }

        // ---- the sliders -------------------------------------------------
        //
        // One bare pill each, and on every page: a level is the thing this panel
        // is opened for most, and burying brightness behind a tab would be the
        // old grid's mistake in a new place.
        //
        // A slider that has a device list is wrapped with it in a group of its
        // own, so the list sits flush under the slider it belongs to while the
        // gap between *sliders* stays uniform.
        Column {
            anchors.left: parent.left
            anchors.right: parent.right

            spacing: Config.controlSliderSpacing

            // Brightness, with the night light beside it and the warmth it is
            // set to underneath.
            //
            // The night light belongs *here* and not in the settings grid, and
            // the reason is the one the mutes already make: it is a second
            // control over the same thing the slider governs — how the screen
            // looks right now — so it is the button at the slider's trailing
            // end, exactly where output mute sits beside volume. A tile two taps
            // away on another page was a setting; this is part of the control.
            //
            // The temperature then has the shape the device lists have: a right
            // click on the *button* expands a slider beneath, pushing the volume
            // row down. Same gesture as a slider's device list, same expansion,
            // same collapse to exactly zero — because "there is more behind this
            // control" should not be two different gestures in one panel.
            Column {
                anchors.left: parent.left
                anchors.right: parent.right

                visible: root.hasBacklight
                spacing: 0

                Item {
                    anchors.left: parent.left
                    anchors.right: parent.right

                    height: Config.controlSliderHeight

                    ControlSlider {
                        anchors.left: parent.left
                        anchors.right: nightLight.left
                        anchors.rightMargin: Config.controlSideGap
                        anchors.verticalCenter: parent.verticalCenter

                        value: BacklightService.level
                        icon: root.brightnessIcon()

                        // The panel is showing this level move under the
                        // cursor, so the OSD watching the same device must
                        // not pop a second copy of it over the top
                        onMoved: level => {
                            AlertService.suppress("backlight");
                            BacklightService.setLevel(level);
                        }

                        // The pills are the one shape in this panel that says
                        // nothing in words — a tile carries its own name and
                        // status line, a slider carries an icon in the knob.
                        // The percentage rides along because the fill answers
                        // "roughly where" and not "what level", and this is
                        // the only surface in the shell that can say it.
                        Tooltip {
                            text: "Brightness · "
                                + Math.round(BacklightService.level * 100) + "%"
                        }
                    }

                    // Active means the shift is *on*, which is this button
                    // reading the same way round as the mutes beside it: lit
                    // when the thing it names is engaged.
                    //
                    // Amber rather than the island's white, because that is the
                    // colour of the effect — a lit white circle for "the screen
                    // is warm" would be the one toggle in the panel whose accent
                    // says nothing about what it does.
                    ToggleButton {
                        id: nightLight

                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter

                        width: Config.controlSideToggleSize
                        height: Config.controlSideToggleSize

                        icon: "sunset"
                        iconSize: Config.controlSideToggleGlyphSize
                        active: TogglesService.nightLight
                        activeColor: Config.amberColor
                        // Live whenever the machine has night light at all.
                        // Gating this on the daemon being up made the button
                        // dead between the daemon's lives, which also took
                        // away the right click that opens the warmth slider.
                        interactive: TogglesService.nightLightAvailable

                        onClicked: {
                            IslandService.interact();
                            TogglesService.toggleNightLight();
                        }

                        // Right click, and Shift+Enter from the keyboard — the
                        // pair that opens a slider's device list, so the one
                        // gesture that means "there is more behind this" is the
                        // same everywhere in the panel.
                        onRightClicked: {
                            IslandService.interact();
                            ControlService.toggleMenu("warmth");
                        }

                        Tooltip { content: warmthTip }

                        Component {
                            id: warmthTip

                            TooltipRows {
                                title: "Night light"
                                accent: TogglesService.nightLight
                                    ? Config.amberColor
                                    : Qt.alpha(Config.foregroundColor, 0.85)
                                minContentWidth: 150

                                // Two facts, not one. The setting is what you
                                // asked for and the daemon is whether anything
                                // is carrying it out — they used to share a
                                // line, so a daemon that had died read as
                                // "Off" and looked like the toggle had failed
                                // to stick. The waiting state is a real and
                                // normal one now: the request is held and
                                // applied the moment hyprsunset is back.
                                rows: [
                                    { k: "State", v: TogglesService.nightLight ? "On" : "Off" },
                                    { k: "Warmth", v: TogglesService.nightLightTemperature + "K" },
                                    { k: "hyprsunset", v: TogglesService.nightLightReady
                                        ? "Running"
                                        : "Not running · applies when it is" },
                                    { k: "Right click", v: "Set the warmth" }
                                ]
                            }
                        }
                    }
                }

                // The warmth, under the brightness it belongs to.
                //
                // Collapses to exactly zero and leaves the scene with it — the
                // same contract ControlDeviceList has, animated on the same
                // duration and easing as the pill's own height, so the volume
                // row below pushes down at the rate the panel grows rather than
                // chasing it (DI-004, DI-020).
                Item {
                    id: warmth

                    anchors.left: parent.left
                    anchors.right: parent.right

                    readonly property real targetHeight: root.warmthMenuOpen
                        ? Config.controlMenuGap + Config.controlSliderHeight : 0

                    height: warmth.targetHeight
                    clip: true

                    // Out of the input path and out of the keyboard ring once
                    // collapsed. `visible` rather than `enabled`, for the reason
                    // the whole panel uses it: a disabled MouseArea is not
                    // reliably out of the input path (DI-008) and the ring walks
                    // on `visible`.
                    visible: warmth.height > 0.001

                    Behavior on height {
                        NumberAnimation {
                            duration: Config.durationStandard
                            easing.type: Config.easingStandard
                        }
                    }

                    ControlSlider {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom

                        height: Config.controlSliderHeight

                        // Filled towards *warmer*, which is why the service
                        // publishes a level rather than the kelvin: more night
                        // light is a lower temperature, and a slider that
                        // emptied as the effect grew would be backwards.
                        value: TogglesService.nightLightLevel
                        icon: "sunset"

                        // Dim while the shift is off, like a muted sink's
                        // slider: the warmth is still a real setting with the
                        // night light off — it is what the next press will
                        // apply — so it stays adjustable and says it is not in
                        // effect.
                        dimmed: !TogglesService.nightLight
                        // The same argument the line above makes about the
                        // night light being off applies to the daemon being
                        // down: the warmth is a stored setting either way, so
                        // it stays adjustable and the request is applied when
                        // there is something to apply it to.
                        interactive: TogglesService.nightLightAvailable

                        // Setting the warmth is also asking for it. A slider you
                        // had to arm with a second control would be a setting
                        // again, which is the thing this stopped being.
                        onMoved: level => {
                            TogglesService.setNightLightLevel(level);

                            if (!TogglesService.nightLight)
                                TogglesService.nightLight = true;
                        }

                        // Kelvin, which the pill cannot show and which is the
                        // number anyone adjusting this is actually after. The
                        // waiting line is the same one the toggle's tooltip
                        // gives, because this slider can be set with no daemon
                        // up and the request simply waits.
                        Tooltip {
                            text: "Night light warmth · "
                                + TogglesService.nightLightTemperature + "K"
                                + (TogglesService.nightLightReady ? ""
                                   : "\nApplies when hyprsunset is running")
                        }
                    }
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

                        // Muted dims it but leaves it adjustable: a muted sink's
                        // level is still a real setting, and the mute is its own
                        // control now. A sink that cannot report a level at all
                        // is a different matter — it dims *and* stops taking
                        // input, but stays, so the output list it opens on a
                        // right click is still reachable.
                        dimmed: VolumeService.sinkMuted || !root.sinkLive
                        interactive: root.sinkLive

                        hasMenu: true
                        menuOpen: root.outputMenuOpen

                        onMoved: level => {
                            AlertService.suppress("volume");
                            VolumeService.setVolume(level);
                        }
                        onMenuRequested: {
                            IslandService.interact();
                            ControlService.toggleMenu("output");
                        }

                        // Says the gesture as well as the level: the output
                        // list behind a right click is the least discoverable
                        // thing in this panel, because nothing about a pill
                        // suggests a second button does anything to it.
                        Tooltip {
                            text: "Volume · "
                                + Math.round(VolumeService.sinkVolume * 100) + "%"
                                + (VolumeService.sinkMuted ? " · muted" : "")
                                + "\nRight click for outputs"
                        }
                    }

                    // Output mute. Active means muted — the button is lit when
                    // the mute is *engaged*, which is what a mute control means
                    // by on. (A page's tiles read the other way round, because
                    // there "on" is the radio being up; these are different
                    // questions and each is lit for its own answer.)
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
                            AlertService.suppress("volume");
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
                        // A source that cannot report a level at all also dims,
                        // and additionally stops taking input: a drag that moved
                        // nothing was the thing to avoid. It stays on screen
                        // though, and its right click still opens the input
                        // list, because picking another device is exactly the
                        // way out of that state.
                        dimmed: VolumeService.sourceMuted || !root.sourceLive
                        interactive: root.sourceLive

                        hasMenu: true
                        menuOpen: root.inputMenuOpen

                        onMoved: level => {
                            AlertService.suppress("mic");
                            VolumeService.setSourceVolume(level);
                        }
                        onMenuRequested: {
                            IslandService.interact();
                            ControlService.toggleMenu("input");
                        }

                        // "No level" is its own state and worth saying: the
                        // default source here is routinely EasyEffects' virtual
                        // node, which publishes no audio interface, and a
                        // dimmed slider that will not move looks broken
                        // without a line explaining that the input list is the
                        // way out.
                        Tooltip {
                            text: "Microphone · "
                                + (!root.sourceLive ? "no level from this device"
                                   : Math.round(VolumeService.sourceVolume * 100) + "%"
                                     + (VolumeService.sourceMuted ? " · muted" : ""))
                                + "\nRight click for inputs"
                        }
                    }

                    // Mic mute. It is the same device as the slider it sits
                    // beside, and the two are read together — "is the mic on,
                    // and how hot" is one question.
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
                            AlertService.suppress("mic");
                            VolumeService.toggleSourceMuted();
                        }

                        Tooltip {
                            text: VolumeService.sourceMuted ? "Unmute microphone" : "Mute microphone"
                        }
                    }
                }

                // Only one list can be open at a time, which
                // ControlService.menu makes true by construction rather than by
                // these two watching each other.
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
    // Three surfaces, one slot. Whichever is open arrives from the right as the
    // panel leaves to the left: an action group (the Power group from the
    // header, a tool tile's options, the power profiles), the Wi-Fi picker, or
    // the Bluetooth device list.
    //
    // **All three are in the scene with nothing open** — at zero opacity, taking
    // no input and contributing no height — rather than loaded and unloaded
    // around the panel: the pill's height has to be able to ease *to* the one
    // arriving, and a surface that does not exist yet has no height to ease to
    // (R-C2). Which is also why their heights are each a step function of their
    // own row counts and the pill reads them through `detailHeight`.
    //
    // They cannot overlap: `ControlService.group` holds one value, so at most
    // one of the three is `visible` (R-A1 asserted the same way the island's own
    // views assert it).
    ControlGroupView {
        id: groupView

        anchors.top: parent.top

        opacity: root.groupShown ? 1 : 0
        x: root.groupShown ? 0 : Config.controlLevelSlide
        // Visible from the frame the level is asked for, not from the frame
        // its fade has got off the ground.
        //
        // The ring skips anything that is not `visible`, and an opacity
        // animating up from 0 is not visible on its first frame — so a walk
        // triggered by the level opening found the level that was *leaving*
        // and nothing of the one arriving. The `|| opacity` half is what keeps
        // it on screen while it fades back out.
        visible: root.groupShown || groupView.opacity > 0.001

        Behavior on opacity {
            NumberAnimation { duration: Config.durationStandard; easing.type: Config.easingStandard }
        }

        Behavior on x {
            NumberAnimation { duration: Config.durationStandard; easing.type: Config.easingStandard }
        }
    }

    // The two pickers, which differ from a group in what they list rather than
    // in how they arrive — same slide, same duration, same contract about
    // height. `open` is what starts and stops their scans, and it is bound to
    // the state rather than to their own `visible`: a scan must stop when the
    // surface *leaves*, not when its fade-out happens to finish.
    ControlWifiView {
        id: wifiView

        anchors.top: parent.top

        open: ControlService.wifiDetailOpen

        opacity: wifiView.open ? 1 : 0
        x: wifiView.open ? 0 : Config.controlLevelSlide
        // Visible from the frame the level is asked for — see groupView
        visible: wifiView.open || wifiView.opacity > 0.001

        Behavior on opacity {
            NumberAnimation { duration: Config.durationStandard; easing.type: Config.easingStandard }
        }

        Behavior on x {
            NumberAnimation { duration: Config.durationStandard; easing.type: Config.easingStandard }
        }
    }

    ControlBluetoothView {
        id: bluetoothView

        anchors.top: parent.top

        open: ControlService.bluetoothDetailOpen

        opacity: bluetoothView.open ? 1 : 0
        x: bluetoothView.open ? 0 : Config.controlLevelSlide
        // Visible from the frame the level is asked for — see groupView
        visible: bluetoothView.open || bluetoothView.opacity > 0.001

        Behavior on opacity {
            NumberAnimation { duration: Config.durationStandard; easing.type: Config.easingStandard }
        }

        Behavior on x {
            NumberAnimation { duration: Config.durationStandard; easing.type: Config.easingStandard }
        }
    }
}
