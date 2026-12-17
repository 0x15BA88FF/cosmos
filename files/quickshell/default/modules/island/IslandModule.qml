import Quickshell
import Quickshell.Io
import Quickshell.Services.SystemTray
import Quickshell.Wayland
import QtQuick
import QtQuick.Window
import QtQuick.Effects

import "../../config"
import "../../services"
import "../alerts"
import "../notifications"

import "views"

PanelWindow {
    id: island

    readonly property int maxWidth: 640
    readonly property int padding: 6
    readonly property int compactPillHeight: 36

    // Panel metrics come from whichever slot is active, which declares them
    // itself (see ViewSlot.contentHeight / horizontalPadding). Exactly one
    // slot is active, so the Math.max picks that one out.
    //
    // This used to be `view === "status" ? statusView.implicitHeight ... `,
    // i.e. the container reaching into one particular view for its own
    // geometry (DI-017). Adding a second view with its own metrics meant
    // adding a second special case here; now it means declaring metrics at
    // that view's slot.
    // **Every slot has to be listed in all three.** A slot left out of these
    // is not a slot that merely fails to size the pill: it reports nothing, so
    // the `Math.max` falls to the next-largest contributor, which while that
    // view is the active one is *zero*. Measured on the assistant before it was
    // added here — the view was shown, took the pill and the one-visible-surface
    // invariant held, and the pill drew 12px wide with the content clipped out
    // of it. That is the failure mode to recognise, because nothing about it
    // looks like a missing entry in a list.
    readonly property real activeSlotHeight: Math.max(
        defaultSlot.targetHeight, recordingSlot.targetHeight,
        statusSlot.targetHeight,
        workspacesSlot.targetHeight, applicationsSlot.targetHeight,
        speechSlot.targetHeight, clockSlot.targetHeight,
        launcherSlot.targetHeight, menuSlot.targetHeight,
        controlSlot.targetHeight, agentSlot.targetHeight)

    readonly property real activeSlotWidth: Math.max(
        defaultSlot.targetWidth, recordingSlot.targetWidth,
        statusSlot.targetWidth,
        workspacesSlot.targetWidth, applicationsSlot.targetWidth,
        speechSlot.targetWidth, clockSlot.targetWidth,
        launcherSlot.targetWidth, menuSlot.targetWidth,
        controlSlot.targetWidth, agentSlot.targetWidth)

    readonly property real activeSlotPadding: Math.max(
        defaultSlot.targetHorizontalPadding, recordingSlot.targetHorizontalPadding,
        statusSlot.targetHorizontalPadding,
        workspacesSlot.targetHorizontalPadding, applicationsSlot.targetHorizontalPadding,
        speechSlot.targetHorizontalPadding, clockSlot.targetHorizontalPadding,
        launcherSlot.targetHorizontalPadding, menuSlot.targetHorizontalPadding,
        controlSlot.targetHorizontalPadding, agentSlot.targetHorizontalPadding)

    // Falls back to the compact pill while no slot is active, which happens
    // for a frame during startup and whenever a notification surface owns
    // the panel instead of the conveyor
    readonly property real pillHeight: activeSlotHeight > 0
        ? activeSlotHeight : compactPillHeight
    readonly property int pillHorizontalPadding: activeSlotPadding > 0
        ? activeSlotPadding : padding
    // Tallest the conveyor ever gets, for the window's reservation
    readonly property int statusPillHeight:
        statusSlot.contentHeight + 2 * statusSlot.verticalPadding

    // Vertical room reserved under the pill for its drop shadow
    readonly property int shadowRoom: 40
    // The default status view owns a tooltip that extends below its pill.
    // Reserve the largest reference tooltip once, rather than resizing the
    // layer surface on every hover animation.
    readonly property int statusTooltipRoom: 120

    // The tallest the pill ever gets (the expanded media card) and the
    // largest room any of its states needs underneath it. The layer surface
    // reserves both in every state, so entering/leaving the media card or
    // the status view never resizes the surface mid-animation: a resize
    // forces a buffer resync with the compositor and reads as a small jolt
    // at the start/end of the morph.
    // Also reserves the notification centre's fixed height unconditionally —
    // same trick as mediaView.implicitHeight above: reserving it whether or
    // not the panel is actually open means opening/closing it never changes
    // this max, so it never triggers a surface resize (and its jolt) at all.
    // The centre is the only notification surface the pill ever becomes; the
    // toasts float below the island and get their own term in implicitHeight.
    // The launcher's term is Config.launcherMaxHeight — a full eight rows —
    // and not its current height, deliberately. Typing changes the row count
    // on nearly every keystroke, so a term that tracked the live height would
    // resize the layer surface per keystroke (DI-003). Reserving the maximum
    // once means the pill morphs inside room it already has. (The notification
    // centre's 660 currently dominates this, so in practice the reservation
    // does not move at all; the term is here so that stays true if the centre
    // ever gets shorter.)
    // The icon menu's term is Config.menuMaxHeight for the same reason the
    // launcher's is its maximum rather than its current height: walking into a
    // submenu changes the row count, and a reservation that tracked the live
    // height would resize the layer surface in the middle of the morph.
    // The control centre's term is Config.controlMaxHeight — a full page, all
    // three sliders and an open device list — and not its current height,
    // for the same reason the launcher's and the menu's are their maximums:
    // opening a device list changes the height, and a reservation that tracked
    // the live one would resize the layer surface in the middle of the morph
    // (DI-003).
    readonly property real maxPillHeight:
        Math.max(compactPillHeight, statusPillHeight, mediaView.implicitHeight,
                 Config.notificationPanelHeight, Config.launcherMaxHeight,
                 Config.menuMaxHeight, Config.controlMaxHeight)
    // NOTE: shadowRoom and statusTooltipRoom are deliberately *not* combined
    // into one reservation any more — see implicitHeight below.

    // Height of the hover strip that catches the cursor while the island
    // is hidden
    readonly property int hoverStripHeight: 4

    // The notch: shown while the cursor is on the top edge and the island is
    // not open. It is the affordance for opening — hover reveals it, clicking
    // it opens the island committed and dimmed.
    readonly property bool notchVisible: !IslandService.shown && IslandService.hovered

    // Width of the island while closed: the default view's own width, since
    // that is the view a click will open into. Shared by the notch and the
    // hover catch strip so the thing the user sees and the thing that accepts
    // the click are the same size by construction.
    readonly property real closedWidth:
        defaultSlot.implicitWidth + island.pillHorizontalPadding * 2

    // The expanded media card is taller than the pill. The window already
    // reserves that room in every state (maxPillHeight above), so this flag
    // only keeps the reserved height for the hover catcher and alert stack
    // through the collapse morph, which plays out inside the reserved room
    property bool mediaRoom: false

    readonly property int reservedPillHeight:
        (IslandService.mediaExpanded || mediaRoom) ? mediaView.implicitHeight : pillHeight

    // Gap kept between the island pill and the alert stack while both show
    readonly property int alertGap: 12

    // The notification *centre* takes over the pill: the island morphs into
    // the panel and widens to its reading width.
    //
    // Arriving toasts deliberately do not. They are an alert surface — their
    // own stack floating below the island (see toastStack at the bottom of
    // this file) — so a notification never drops the view you were on, never
    // widens the pill and never forces the island open (DI-041). Everything
    // guarded by this flag is about the centre only.
    readonly property bool notificationOpen: NotificationService.panelOpen

    // Whether the pill is currently a *panel* rather than a capsule, i.e.
    // whether it wears a fixed corner radius instead of half its own height.
    //
    // Four surfaces are panels now: the notification centre, the launcher, an
    // icon's menu and the control centre. All are tall enough that a capsule
    // radius (half the height) would round them into an oval, which is the
    // problem the cornerMorph machinery below exists to solve — so each joins
    // it rather than getting its own copy of it.
    readonly property bool panelShape:
        island.notificationOpen || IslandService.launcherOpen
        || IslandService.menuOpen || IslandService.controlOpen
        || IslandService.clockOpen

    // The corner the current panel wants. All four agree today (20), and they
    // are still read separately: they are different surfaces' metrics and
    // nothing should make one quietly follow another.
    readonly property real panelCorner: island.notificationOpen
        ? Config.notificationRadius
        : IslandService.menuOpen
            ? Config.menuRadius
            : IslandService.controlOpen
                ? Config.controlRadius
                : IslandService.clockOpen
                    ? Config.clockRadius : Config.launcherRadius

    // The notification centre lives in the pill (declared later in this
    // file); the id still resolves document-wide, but guard against it being
    // unset during the very first binding evaluation.
    readonly property real notificationSurfaceHeight:
        notificationView ? notificationView.reservedHeight : 0
    // How much vertical room the panel is currently holding. The reserved
    // pill height only covers the compact pill and the media card, so the
    // notification centre — which is taller and reserves its own held
    // height — wins whenever it is up.
    readonly property real panelReservedHeight:
        Math.max(reservedPillHeight, island.notificationSurfaceHeight)

    // Held height of the floating toast stack (declared at the bottom of this
    // file); 0 whenever no toast is up.
    readonly property real toastStackHeight:
        toastStack ? toastStack.reservedHeight : 0

    // Clamp a stack of `height` starting at `top` so it stays on screen. At
    // the notification centre's full height there is only room for about one
    // card underneath it, so without this a tall panel would push the stacks
    // off the bottom entirely.
    function stackTop(top, height) {
        return Math.max(Config.outerGap,
            Math.min(top, island.screenHeight - island.shadowRoom - height));
    }

    // Where the floating stacks begin once the island is open: directly below
    // whatever the pill is holding.
    //
    // Single source of truth, used by both the stacks' own positions and the
    // window height below. Those were two separate expressions that happened
    // to agree on the stack's position but disagreed on the window's: the
    // height expression added the shift on top of maxPillHeight, which already
    // contains the notification panel's full height, double-counting the
    // surface by 384px. That overshoot was what resized the Wayland surface at
    // the start of every notification morph (DI-003) and pushed the window
    // past the bottom of the screen (DI-010).
    readonly property real stacksTop:
        Config.outerGap + panelReservedHeight + island.alertGap

    // While the island is closed the stacks slide up into its spot, which is
    // the arrangement the alert stack has always had. Expressed as a lift off
    // the open positions rather than a second set of them, so the window keeps
    // reserving from the open — always the lower — positions and opening the
    // island never resizes the layer surface.
    readonly property real stacksLift: IslandService.shown
        ? 0 : island.stacksTop - Config.outerGap

    // Toasts come first, directly under the island; alerts stack below them.
    //
    // That order is deliberate. An OSD (volume, workspace, charger) is
    // glanceable and lasts a moment; a toast is something you read and may
    // click an action on. Putting the alerts on top would let a volume tap
    // shove a notification down the screen out from under the cursor, which is
    // how you end up pressing the wrong action. This way an arriving OSD
    // appears below everything and moves nothing.
    readonly property real toastStackTop:
        island.stackTop(island.stacksTop, island.toastStackHeight)

    readonly property real alertStackTop: island.stackTop(
        island.toastStackHeight > 0
            ? island.toastStackTop + island.toastStackHeight + island.alertGap
            : island.stacksTop,
        alertStack.targetContentHeight)

    // Fallback keeps the clamp below inert until the screen is known
    readonly property real screenHeight: island.screen ? island.screen.height : 100000

    // Scroll-to-cycle direction preferences, one per device kind, seeded
    // from Config and flippable at runtime so they can be tried without an
    // edit. Both default to false: the compositor has already applied each
    // device's natural-scroll setting, so the base sign mapping is correct
    // for them. See Config.scrollInvertCycle*
    property bool scrollInvert: Config.scrollInvertCycle
    property bool scrollInvertTouchpad: Config.scrollInvertCycleTouchpad

    // Last wheel event the island acted on, for diagnosing touchpad scroll
    // behaviour: read it with `quickshell ipc call islandDebug geom`
    property var lastWheel: ({})

    // The views ride a vertical conveyor. conveyorTarget is the settled
    // position in cycle steps, kept unwrapped so consecutive cycles never
    // jump; every effective view change (cycling, peeking, resets) advances
    // it by the shortest signed step count between the old and new views.
    // conveyor follows conveyorTarget through the Behavior below and is
    // what the slots read for their positions. The target is kept apart
    // from the visual value so an interrupted animation can never corrupt
    // the accumulator: advancing from the animated midway value would
    // freeze that midway stop as the new base and lose the rest of the
    // travel, drifting the conveyor off the active view
    property int conveyorTarget: 0

    property real conveyor: conveyorTarget

    // Only animates while the island shows: changes made while hidden —
    // mostly the reset back to the default view after a hide — snap into
    // place instead of sliding. The hidden pill is a tiny circle parked
    // off-screen, so a slide started there may not get a frame until the
    // island opens again, which would play the reset slide during the open
    // and show the wrong view first
    Behavior on conveyor {
        enabled: IslandService.shown
        NumberAnimation {
            duration: Config.animationDuration
            easing.type: Config.easingStandard
        }
    }

    readonly property string view: IslandService.view

    // Whether the island actually holds the keyboard, *observed* rather than
    // assumed: Qt reports activeFocus only when the compositor has given this
    // surface keyboard focus. Everything that tells the user where their
    // keystrokes are going reads this — the selection ring, and the dim
    // backdrop — so the UI cannot claim the keyboard when it does not have it.
    //
    // It becomes true either because the island asked for Exclusive focus
    // (Super+I), or because the user clicked it while it held OnDemand focus.
    //
    // A text field inside the island counts too, and has to. This reads "does
    // this surface have the keyboard", and the honest answer is yes whichever
    // item inside it holds focus — but `keyHandler` is only one of them, and it
    // *loses* Qt focus to the field the moment the launcher opens. Reading
    // keyHandler alone, the island would conclude it had lost the keyboard
    // while the user was typing into it: it would blank the selection ring
    // (harmless) and then start the focusRegain cycle below, which asserts
    // Exclusive focus and never steps back down — and Exclusive suppresses
    // pointer delivery for the whole client, so clicking a launcher row would
    // stop working. The ring's own emptiness is handled where it belongs, in
    // activeViewRoot(), which has no targets to walk while the launcher is up.
    //
    // Several fields now, and they split on whether they are focused on
    // arrival. The launcher's is, the Wi-Fi picker's passphrase is (it is
    // opened by clicking the network you want, so typing is the next thing that
    // happens), and so are the clock panel's alarm form and note editor — each
    // of those is reached by pressing a plus, which is an unambiguous "I am
    // writing something". The clock panel's *task* input is not: that page is
    // one tab of eight, and grabbing the keyboard on arrival would take the
    // arrow keys off the rail the moment you landed on it. So this is false
    // there until the field is asked for — and true for as long as any of them
    // holds focus, which is what keeps the island from fighting it.
    readonly property bool keyboardActive:
        keyHandler.activeFocus || launcherView.inputFocused
        || clockView.inputFocused || controlView.inputFocused

    // A committed island wants the keyboard, however it was opened. The
    // keyboardFirst distinction only decides whether focus has to be *taken*
    // without a click; once the island is up and dimmed, keystrokes belong to
    // it either way. criticalOpen is excluded: an automatic open must never
    // steal the keyboard from whatever the user is typing in.
    readonly property bool wantsKeyboard:
        IslandService.committed && !IslandService.criticalOpen

    // Exclusive is the only way to take focus without a click, but holding it
    // costs the pointer for the whole client — that is what stopped the dim
    // backdrop receiving a click (DI-031). So it is held only until focus is
    // actually in hand, then released to OnDemand.
    //
    // The catch, and why focus has to be re-taken: under OnDemand the
    // compositor may reassign keyboard focus freely, and a workspace switch
    // does exactly that — it focuses the new workspace's window and the island
    // silently stops receiving keys (DI-033). So whenever focus is lost while
    // the island still wants it, Exclusive is asserted again and the cycle
    // repeats. Steady state is OnDemand; Exclusive is a momentary grab.
    property bool focusSettled: false

    readonly property bool wantsExclusiveFocus:
        island.wantsKeyboard && !island.focusSettled

    onWantsKeyboardChanged: {
        if (!island.wantsKeyboard) {
            focusStepDown.stop();
            focusRegain.stop();
            island.focusSettled = false;
            return;
        }

        // Already focused (the click that committed it also granted focus):
        // nothing to grab, just release Exclusive again. Otherwise leave
        // focusSettled false so Exclusive takes it, and arm the same watchdog
        // that recovers a focus *loss* — because sometimes the compositor
        // just never grants the Exclusive request this triggers, and nothing
        // else would ever retry it: without this, keyboardActive stays false
        // forever and onKeyboardActiveChanged's false branch (where
        // focusRegain normally gets restarted) never fires, since it only
        // fires on a true-to-false transition.
        if (island.keyboardActive)
            focusStepDown.restart();
        else {
            island.focusSettled = false;
            island.beginFocusRegain();
        }
    }

    // Release Exclusive once focus has actually arrived
    Timer {
        id: focusStepDown

        interval: Config.durationStandard
        repeat: false
        onTriggered: island.focusSettled = true
    }

    // ---- retaking focus, without locking the user out ---------------------
    //
    // Re-take focus that something else claimed — or that the compositor never
    // granted in the first place — while the island still wants it.
    //
    // **This used to fire once and then go quiet forever, and that was the
    // dead-island bug.** One retry, and if the compositor did not answer it
    // nothing ever asked again: `focusRegain` is only armed from
    // `onWantsKeyboardChanged` and from `onKeyboardActiveChanged`'s false
    // branch, and the latter only fires on a true-to-false *transition* — so an
    // island that never got focus at all never saw another attempt.
    //
    // The state that left behind is worse than "no keyboard". Exclusive stays
    // asserted, and **Exclusive suppresses pointer delivery for the whole
    // client** (DI-031) — so the dim backdrop stops taking clicks too. The
    // island is then open, deaf and unclickable: no Escape, no click-away,
    // nothing but waiting for it to time out.
    //
    // Measured: the request is refused reliably in the seconds after a config
    // reload, when the surface is being recreated under it, and granted first
    // time in steady state. So the answer is not to ask harder.
    //
    // **Exclusive is pulsed, not held.** Each attempt asserts it for
    // `focusGrab` and then drops back to OnDemand for `focusRest`, so the
    // pointer is alive for most of every second the island is trying — the
    // backdrop keeps taking clicks and the island stays dismissable the whole
    // time. A click is itself a focus grant under OnDemand, which makes the
    // rest window useful rather than merely harmless.
    //
    // After `focusMaxAttempts` the loop stops and leaves the surface on
    // OnDemand. That is a real stand-down, not a hidden retry: a degraded
    // island you can click out of beats a perfect one you cannot, and a click
    // re-arms the whole thing (see the pill's own handler).
    property int focusAttempts: 0

    // How long one grab is held before standing back down, and how long the
    // pointer gets between grabs. A compositor that is going to answer answers
    // within a frame or two; 350ms is generous and still short enough that
    // nobody notices a click not landing.
    readonly property int focusGrab: 350
    readonly property int focusRest: 500

    // Six grabs, about five seconds of trying.
    readonly property int focusMaxAttempts: 6

    function beginFocusRegain(): void {
        island.focusAttempts = 0;
        focusRegain.restart();
    }

    Timer {
        id: focusRegain

        // Short while a grab is up, longer while resting on OnDemand
        interval: island.focusSettled ? island.focusRest : island.focusGrab
        repeat: true

        onTriggered: {
            if (!island.wantsKeyboard || island.keyboardActive) {
                island.focusAttempts = 0;
                focusRegain.stop();
                return;
            }

            // Mid-grab: let go, so the pointer comes back before trying again.
            if (!island.focusSettled) {
                island.focusSettled = true;
                return;
            }

            if (island.focusAttempts >= island.focusMaxAttempts) {
                // Said out loud once per open, because an island that cannot
                // take the keyboard is a compositor-level fact worth seeing in
                // the log rather than a mystery the next time it happens.
                console.warn("island: the compositor did not grant keyboard "
                    + "focus in " + island.focusAttempts + " attempts; "
                    + "staying on OnDemand — clicking the island will grant it "
                    + "and restart this");

                focusRegain.stop();
                return;
            }

            island.focusAttempts++;

            // Down to Exclusive. A genuine value change, which is the point:
            // assigning false to an already-false property is a no-op in QML
            // and Hyprland would never hear about it — which is why this is a
            // pulse and not a re-assert.
            island.focusSettled = false;
        }
    }

    // The hard stop, and the one guarantee that makes the island always
    // recoverable: Exclusive is a *momentary* grab by design, so it must never
    // be held for longer than it takes to be answered.
    //
    // Independent of the pulse above on purpose. That loop reasons about why
    // focus is missing and can be wrong about it, or be stopped by something
    // that forgot to re-arm it; this one only watches the clock on the single
    // state that can lock the user out, and releases it.
    Timer {
        id: exclusiveWatchdog

        interval: island.focusGrab * 3
        repeat: false

        onTriggered: {
            if (!island.wantsExclusiveFocus)
                return;

            console.warn("island: Exclusive keyboard focus held for "
                + exclusiveWatchdog.interval + "ms without being granted; "
                + "releasing it so the pointer is not suppressed");

            island.focusSettled = true;
        }
    }

    onWantsExclusiveFocusChanged: {
        if (island.wantsExclusiveFocus)
            exclusiveWatchdog.restart();
        else
            exclusiveWatchdog.stop();
    }

    // Geometry stays at the open size until the close fade finishes, then
    // snaps to the tiny parked circle while invisible. This keeps opening
    // and closing size-free instead of shrinking through the fade
    property bool pillOpen: false

    // Clickable targets in the active view, in visual order. Common buttons
    // expose their own clicked signal; raw MouseAreas (pins, workspaces, tray
    // items) are the targets themselves. Refresh whenever the view or its
    // contents change
    property var keyboardItems: []
    property int selectedIndex: -1

    // Focus memory, keyed by keyboard context (the cycle view, or an actions
    // submenu row as "actions:<sub>"). While the island stays open it holds
    // the button that had focus last, so back-navigation and view changes can
    // resume there instead of snapping to the first button; dropped when the
    // island closes, so a fresh open starts from the first button again
    property var focusMemory: ({})

    // Keyboard press state. Enter/Space fires the primary action on release
    // so a held key can become a long press; hold-to-confirm buttons arm on
    // press instead. pressedItem is captured so a view change cannot redirect
    // a release to a different target
    property var pressedItem: null
    property bool selectionKeyDown: false
    property bool selectionLongFired: false
    property bool selectionModifierFired: false
    readonly property int longPressDelay: 650

    // The continuous control the keyboard has stepped into, if any.
    //
    // A slider takes all four arrow keys while it is engaged, which is what an
    // arrow key means on a slider — and is exactly why it cannot simply take
    // them the moment the ring lands on it: the arrows are then the only keys
    // left to leave with, and they do not leave. Enter steps in, Enter or
    // Escape steps out, and the ring is free in between.
    //
    // Held as the item rather than as a flag, and `engaged` requires it to
    // still *be* the selection: any move of the ring therefore disengages by
    // construction, and an item destroyed under it (a device list collapsing)
    // cannot leave the arrows pointed at something that is gone.
    property var engagedItem: null

    readonly property bool engaged: island.engagedItem !== null
        && island.engagedItem === island.selectedItem

    readonly property var selectedItem:
        selectedIndex >= 0 && selectedIndex < keyboardItems.length
            ? keyboardItems[selectedIndex] : null

    // Bumped whenever the selected item or its geometry may have moved.
    // mapToItem() is not reactive, so the selection ring binding reads this
    // to re-map the target
    property int layoutTick: 0

    // Whether the active surface says the selected target has scrolled out of
    // its own window. The ring is a child of the pill rather than of whatever
    // Flickable the target lives in, so nothing clips it — a card the wheel
    // carried off under a keyboard selection would keep its outline drawn
    // across the notification centre's header. Only the centre answers this
    // today; a view that declares nothing is unaffected, like every other
    // keyboard opt-in in here.
    //
    // Reads layoutTick so it re-asks as the content moves: the position it
    // depends on comes from mapToItem(), which is not reactive.
    readonly property bool selectionOccluded: {
        const tick = island.layoutTick;
        const item = island.selectedItem;
        if (!item)
            return false;

        const view = activeViewRoot();
        if (!view || typeof view.keyboardOccluded !== "function")
            return false;

        return view.keyboardOccluded(item) === true;
    }

    onKeyboardActiveChanged: {
        if (keyboardActive) {
            refreshSelection(true);

            // Not while the launcher — or a text field of this view's own,
            // the Wi-Fi passphrase and the clock panel's task, alarm-label and
            // note fields — owns the keyboard: taking focus back to keyHandler
            // here would pull it straight back out of whichever field just
            // got it.
            //
            // This is the reason those fields read as unfocusable rather than
            // merely unfocused: `keyboardActive` already counts a focused
            // field (see its own definition above), so forceActiveFocus() on
            // one of them — clicking the Wi-Fi picker's network, opening the
            // alarm form, pressing the notes page's plus — flips
            // `keyboardActive` through this very handler.
            // Without the field terms below, the branch ran anyway, and
            // `Qt.callLater` handed the keyboard straight back to keyHandler
            // on the next tick: the field looked focused for a frame and then
            // silently lost every keystroke after, before the user had typed
            // a single character.
            if (!IslandService.launcherOpen && !clockView.inputFocused
                    && !controlView.inputFocused)
                Qt.callLater(function() { keyHandler.forceActiveFocus(); });

            focusRegain.stop();

            // Exclusive has done its job once focus is in hand; step down to
            // OnDemand so the pointer comes back (see focusSettled)
            if (island.wantsExclusiveFocus)
                focusStepDown.restart();
        } else {
            focusStepDown.stop();
            cancelSelectionPress();
            selectedIndex = -1;

            // Something else took the keyboard while the island still wants
            // it — take it back
            if (island.wantsKeyboard)
                island.beginFocusRegain();
        }
    }

    onViewChanged: {
        // Anchor the settled conveyor position to the active cycle view
        // itself instead of the previous view name. A view can change while
        // a status or speech view is parked on top (e.g. a notification
        // peek), and leaving that parked state must not keep the conveyor
        // on the old view: the active slot would render there while focus
        // and clicks go to the new view.
        const n = IslandService.views.length;
        const to = IslandService.viewCycleIndex(view);
        if (to >= 0) {
            const current = ((conveyorTarget % n) + n) % n;
            let d = (to - current + n) % n;
            if (d > n / 2)
                d -= n;
            conveyorTarget += d;
        }

        if (keyboardActive) {
            cancelSelectionPress();
            refreshSelection(true);
            // ...and again once the swap has faded in — see selectionSettle
            selectionSettle.restart();
        }
    }

    // Active view's root item, used to collect its clickable targets
    function activeViewRoot() {
        // The launcher takes keystrokes as text and drives its own selection,
        // so there is no ring here: Up/Down move its list, not a ring, and the
        // keys never reach island.handleKey while its field has focus.
        // Returning null is what keeps the ring from drawing itself over a row
        // it does not control. Asked first, because the launcher owning the
        // keyboard outright outranks every other surface.
        if (IslandService.launcherOpen)
            return null;

        // The notification centre replaces the cycled view while it is up, and
        // the ring walks the panel it morphed into: its header's two controls,
        // each group's chevron, and every card's body, dismiss and action
        // buttons. The panel rather than NotificationView, which is only the
        // surface's size bookkeeping — the panel is what has the targets and
        // what answers keyboardReveal and keyboardOccluded, since the list
        // scrolls under its own ring.
        if (island.notificationOpen)
            return notificationView.panel;

        // The expanded media card replaces the cycled view while it is open,
        // so the keyboard ring walks its transport controls instead
        if (IslandService.mediaExpanded)
            return mediaView;

        switch (view) {
        case "default": return defaultView;
        // The recording view is one target — the whole row, which opens the
        // Tools page — so the ring lands on it and Enter goes where the click
        // goes
        case "recording": return recordingView;
        case "status": return statusView;
        case "workspaces": return workspacesView;
        case "applications": return applicationsView;
        case "speech": return speechView;
        // The clock panel: the ring walks the current view's own controls and
        // the column of dots beside them
        case "clock": return clockView;
        // An icon's menu: the ring walks its rows, which are plain
        // MouseAreas like the icons the menu was opened from
        case "menu": return menuView;
        // The control centre: the ring walks its tiles, its sliders and —
        // while one is expanded — the rows of its device list
        case "control": return controlView;
        default: return null;
        }
    }

    // Depth-first walk of the active view. A common button (clicked signal)
    // or a hold-to-confirm button (held signal) is a target; raw MouseAreas
    // are targets too. Once a target is found its children are skipped so
    // the MouseArea inside a button isn't collected twice
    function collectKeyboardItems(item, out) {
        if (!item || !item.visible)
            return;

        for (let i = 0; i < item.children.length; i++) {
            const child = item.children[i];
            if (!child.visible)
                continue;

            // Wide pointer-only areas (the card's seek track) opt out so
            // Left/Right stay on the buttons
            if (child.keyboardSkip === true)
                continue;

            if (typeof child.clicked === "function" || typeof child.held === "function") {
                if (child.width > 0 && child.height > 0)
                    out.push(child);
                continue;
            }

            collectKeyboardItems(child, out);
        }
    }

    // Key of the button group the current selection lives in: a cycle view,
    // or an actions submenu row ("actions" plus ":" plus the sub, "" for the
    // main row). Focus memory is kept per key so back-navigation into a parent
    // context resumes that context's own remembered button
    function keyboardContext(): string {
        // The notification centre keys its own context rather than borrowing
        // the cycle view it is covering: the two have nothing to do with each
        // other, and sharing a key had the centre resume the remembered index
        // of the view behind it and vice versa.
        if (island.notificationOpen)
            return "notifications";
        // Each level of a menu is its own list, so each keys its own
        // context and stepping back out of a submenu returns to the entry it
        // was entered from rather than to the top of the parent menu
        if (view === "menu")
            return "menu:" + IslandService.menuKind
                + ":" + IslandService.menuPath.length;
        // Each of the control centre's pages is its own list of controls, and
        // so is each of the states it can be in: expanding a device list adds
        // rows to the middle of that list, and opening a group replaces it
        // outright. So all three key the context — turning a page and coming
        // back, or closing a list or a group, returns the ring to the control it
        // was on rather than to the top of the panel
        if (view === "control")
            return "control:" + ControlService.pageName
                + ":" + ControlService.menu + ":" + ControlService.group;
        // Each of the clock panel's views is its own list of controls, so each
        // keys its own context — paging away and back returns the ring to the
        // control it was on rather than to the top of the panel
        if (view === "clock")
            return "clock:" + ClockPanelService.pageName;
        return view;
    }

    // Remember the settled focus for the current context, so back-navigation
    // and view changes can resume here instead of snapping to the first button
    function rememberFocus() {
        if (selectedIndex >= 0 && selectedIndex < keyboardItems.length
            && !IslandService.mediaExpanded)
            focusMemory[keyboardContext()] = selectedIndex;
    }

    // Rebuild the target list. reset moves the selection back to the first
    // target (new view, new submenu); otherwise the old index is kept when
    // it still exists, so activating a toggle doesn't jump the ring away.
    // The one exception is the expanded media card, which seeds its ring on
    // the transport's primary action (play/pause)
    // While the island stays open, a reset-driven rebuild (view change,
    // submenu swap, tray toggle) resumes at the remembered button of the
    // context being entered when one exists, so going into a submenu and back
    // or into a view and back returns to where the user was instead of
    // starting over at the first button
    function refreshSelection(reset) {
        if (reset)
            cancelSelectionPress();

        const previous = selectedIndex;
        const items = [];
        const rootItem = activeViewRoot();

        if (rootItem)
            collectKeyboardItems(rootItem, items);

        keyboardItems = items;

        if (items.length === 0)
            selectedIndex = -1;
        else if (reset || previous < 0 || previous >= items.length) {
            // The expanded media card seeds its keyboard ring on the
            // transport's primary action (play/pause) instead of the first
            // skip button, so Enter/Space land on play/pause to start with
            selectedIndex = -1;
            if (IslandService.mediaExpanded) {
                for (let i = 0; i < items.length; i++) {
                    const item = items[i];
                    if (item && item.primary === true) {
                        selectedIndex = i;
                        break;
                    }
                }
            }
            if (selectedIndex < 0) {
                // Resume the remembered focus when this context was visited
                // before within this open session; a context seen for the
                // first time starts at the first target
                const remembered = focusMemory[keyboardContext()];
                selectedIndex = (remembered !== undefined
                    && remembered >= 0 && remembered < items.length)
                    ? remembered : 0;
            }
        }
        else
            selectedIndex = previous;

        layoutTick++;

        rememberFocus();

        // A resumed or re-seated selection can be on a page the view is not
        // showing (focus memory outlives a page change, and the control
        // centre's ring is its whole grid), so the view gets the same chance
        // to bring it into view that a deliberate move gets
        revealSelection();
    }

    // Move the ring to a target that has already been chosen, with the
    // bookkeeping every move needs: the press in flight is cancelled (which
    // also disengages a continuous control), the ring re-maps, the focus is
    // remembered for this context, and the view gets to bring the new target
    // into view.
    function selectTarget(at) {
        cancelSelectionPress();

        selectedIndex = at;
        layoutTick++;

        rememberFocus();
        revealSelection();
    }

    // Step the ring in collection order. What Tab does everywhere, and what
    // the arrows do on every surface that is a single row or a single column
    // (see moveDirection for the one that is neither).
    function moveSelection(delta) {
        cancelSelectionPress();

        if (keyboardItems.length === 0)
            refreshSelection(false);

        const count = keyboardItems.length;
        if (count === 0)
            return;

        selectTarget(((selectedIndex + delta) % count + count) % count);
    }

    // Whether a target is a continuous control: one exposing
    // `keyboardAdjust(direction)`, which today means the control centre's
    // three sliders. Declaring the function is the whole opt-in, in keeping
    // with how the ring already discovers its targets (a `clicked` or `held`
    // function makes an item a target at all).
    function canEngage(item) {
        return item !== null && typeof item.keyboardAdjust === "function";
    }

    // Offer an arrow key to the selected target as a *value change* rather
    // than as navigation, and report whether it took it.
    //
    // For a continuous control the arrow keys mean "move the value", which is
    // what they mean on a slider everywhere else. `direction` is +1 for
    // up/right and -1 for down/left; the control decides what one step is, so
    // the keyboard and the wheel cannot disagree about it (see
    // ControlSlider.step).
    //
    // But only while the control is *engaged*. A slider that claimed the
    // arrows the moment the ring landed on it was a trap: all four arrows were
    // gone, so there was no key left to move on with and Tab was the only way
    // out of the panel — reaching the mic slider past the volume one meant
    // discovering that. So a slider is stepped into with Enter, and the ring
    // moves freely until then. Nothing else is affected: every other target
    // has no `keyboardAdjust` and never engages.
    function adjustSelection(direction) {
        if (!island.engaged)
            return false;

        IslandService.interact();
        island.engagedItem.keyboardAdjust(direction);
        return true;
    }

    // Step into or out of the selected continuous control, and report whether
    // there was one to step into. Enter does both, which is what makes the
    // mode discoverable: the key that activates everything else in the ring is
    // the key that hands a slider the arrows and the key that takes them back.
    function toggleEngagement() {
        if (island.engaged) {
            island.engagedItem = null;
            return true;
        }

        if (!canEngage(selectedItem))
            return false;

        island.engagedItem = selectedItem;
        IslandService.interact();
        return true;
    }

    // Offer the move to the selected target as a *scroll of its own list*.
    //
    // A windowed list — an icon's menu, a device list — only has items for the
    // rows on screen, so the ring has nothing to walk onto past the window's
    // edge and the move wrapped around to the top instead. A row at that edge
    // exposes `keyboardScroll(direction)` and scrolls the window by one, which
    // keeps the selection where it is and brings the next row under it. A row
    // that is not at an edge, or a window already at its end, declines and the
    // ring moves normally.
    function scrollSelection(direction) {
        const item = selectedItem;
        if (!item || typeof item.keyboardScroll !== "function")
            return false;

        if (item.keyboardScroll(direction) !== true)
            return false;

        IslandService.interact();
        return true;
    }

    // ---- directional navigation -------------------------------------------
    //
    // On a surface laid out in two dimensions an arrow key means a direction
    // *on screen*, not a step along the order the targets happen to be written
    // in. The control centre and the clock panel are the two such surfaces: the
    // centre's settings pages are a 2-column grid of tiles, so walking one in
    // collection order made Down from the first tile land on the second — the
    // tile to its *right* — and Right from that one land back on the left of
    // the row below. Which is the jank.
    //
    // So the move is resolved geometrically, in the pill's own coordinates
    // (the frame the selection ring already compares targets in), in two
    // passes:
    //
    //  1. Targets lying in the direction pressed *and* overlapping the source
    //     on the other axis — the same row for a sideways move, the same
    //     column for a vertical one — nearest first. The overlap test is what
    //     keeps Right on a top-row tile from leaving the page for the power
    //     button in the corner: it is to the right, but it is not in that row.
    //  2. Vertical moves only, and only when the first pass found nothing: the
    //     nearest target in that direction with the overlap requirement
    //     dropped, so Up from the bottom-left tile still reaches the power
    //     button. Deliberately *not* done sideways — the nearest thing to the
    //     right of the page's bottom row is a mute toggle two rows below, and
    //     jumping there is exactly the jank being removed. A sideways move
    //     with nothing in its row asks the view to page instead.
    //
    // Only the page on screen is in the ring, so a sideways move never finds a
    // control on another page and `pageDirection` below finds no view willing
    // to answer. That is deliberate and it is the control centre's tab rail
    // that paid for it: the rail is three ordinary targets in the ring, so the
    // keyboard reaches a page the way the pointer does. While the pages were
    // anonymous halves of one grid they had no such control, so every tile had
    // to stay in the ring and the grid had to page itself to follow it —
    // `keyboardReveal`, `keyboardRetarget` and `keyboardPageStep`, all three of
    // which the centre has stopped declaring. They are still read here, duck
    // typed like every other keyboard opt-in in this file, for the next surface
    // that scrolls under its own ring.
    //
    // Opt-in per surface, because this is wrong for a vertical list: an icon's
    // menu is in collection order by construction, and its Up/Down also have
    // to drive the window it scrolls.
    function spatialSurface() {
        const view = activeViewRoot();
        return view !== null && view.keyboardSpatial === true;
    }

    // A target's centre and edges in the pill's coordinates. Imperative
    // because mapToItem() is not reactive, which is right here: the only
    // moment the geometry matters is the moment the key arrives.
    function targetBox(item) {
        const p = item.mapToItem(pill, 0, 0);

        return {
            cx: p.x + item.width / 2,
            cy: p.y + item.height / 2,
            x1: p.x, y1: p.y,
            x2: p.x + item.width, y2: p.y + item.height
        };
    }

    function moveSpatial(dx, dy) {
        const from = selectedItem;
        if (!from || from.width <= 0)
            return false;

        const a = targetBox(from);

        let inLine = -1;
        let inLineScore = Infinity;
        let loose = -1;
        let looseScore = Infinity;

        for (let i = 0; i < keyboardItems.length; i++) {
            const item = keyboardItems[i];
            if (!item || item === from || item.width <= 0)
                continue;

            const b = targetBox(item);

            // How far it is *that* way, and how far off to the side. A target
            // level with the source (a mute toggle beside its slider, for a
            // vertical move) scores zero along and is not in the direction
            // pressed at all.
            const along = (b.cx - a.cx) * dx + (b.cy - a.cy) * dy;
            if (along <= 1)
                continue;

            const across = Math.abs((b.cx - a.cx) * dy)
                + Math.abs((b.cy - a.cy) * dx);

            // A pixel of slack at each edge, so two rows that merely touch do
            // not count as overlapping
            const overlaps = dx !== 0
                ? b.y1 < a.y2 - 1 && a.y1 < b.y2 - 1
                : b.x1 < a.x2 - 1 && a.x1 < b.x2 - 1;

            if (overlaps) {
                const score = along + across / 2;
                if (score < inLineScore) {
                    inLineScore = score;
                    inLine = i;
                }
            } else if (dy !== 0) {
                // Sideways distance weighted heavily: this pass is for
                // reaching the one control that is up there, not for finding
                // something across the panel that happens to be closer.
                const score = along + across * 3;
                if (score < looseScore) {
                    looseScore = score;
                    loose = i;
                }
            }
        }

        const at = inLine >= 0 ? inLine : loose;
        if (at < 0)
            return false;

        selectTarget(at);
        return true;
    }

    // Sideways with nothing in this row: the surface may page itself. The
    // control centre's grid answers with the tile that comes into view on the
    // other side, which is what makes Right past the last column turn the page
    // from *any* row — the last page can be short, and row three of page three
    // does not exist.
    function pageDirection(direction) {
        const view = activeViewRoot();
        if (!view || typeof view.keyboardPageStep !== "function")
            return false;

        const next = view.keyboardPageStep(selectedItem, direction);
        if (!next)
            return false;

        const at = keyboardItems.indexOf(next);
        if (at < 0)
            return false;

        selectTarget(at);
        return true;
    }

    // One arrow key, resolved in the order the surfaces expect it: +1 is right
    // and +1 is down, and exactly one of the two is ever non-zero.
    function moveDirection(dx, dy) {
        // A row at the edge of a windowed list scrolls its own window rather
        // than handing the move on. Vertical only — that is the axis the
        // window scrolls on, and a sideways key means nothing to a list row.
        if (dy !== 0 && scrollSelection(dy > 0 ? 1 : -1))
            return;

        if (spatialSurface()) {
            if (moveSpatial(dx, dy))
                return;

            if (dx !== 0 && pageDirection(dx > 0 ? 1 : -1))
                return;

            // A 2D surface with nothing in that direction holds still. It is
            // an edge, and the ring wrapping round to the far side of the
            // panel is how collection order made the arrows unreadable in the
            // first place. Tab still walks everything, in order.
            return;
        }

        moveSelection(dx + dy > 0 ? 1 : -1);
    }

    // Keep the ring and a view that scrolls under it in step, in both
    // directions. Duck-typed on the active view root, the same way every other
    // keyboard opt-in in here is; a view declaring neither is unaffected.
    //
    // The ring moved: ask the view to bring the target into view. The control
    // centre's grid pages to the tile the ring reached, which is what makes
    // all thirteen of its tiles reachable from the keyboard while only six are
    // on screen.
    function revealSelection() {
        const view = activeViewRoot();
        if (!view || typeof view.keyboardReveal !== "function")
            return;

        view.keyboardReveal(selectedItem);
    }

    // The view moved: its content paged or scrolled under the ring, so the
    // selected target may now be out of sight while Enter still activates it.
    // The view answers with the target standing where that one stood, or null
    // to leave the ring alone.
    function retargetSelection() {
        if (!keyboardActive)
            return;

        const view = activeViewRoot();
        if (!view || typeof view.keyboardRetarget !== "function")
            return;

        const next = view.keyboardRetarget(selectedItem);
        if (!next)
            return;

        const at = keyboardItems.indexOf(next);
        if (at < 0 || at === selectedIndex)
            return;

        selectTarget(at);
    }

    // Hold-to-confirm buttons expose beginHold/endHold instead of acting on
    // activation; everything else activates on release.
    //
    // `holdEnabled` is how an item that *has* the two functions says it does
    // not want them used this time. A component cannot declare a function
    // conditionally, so a row that is press-and-hold for some of its contents
    // and an ordinary click for the rest — ControlGroupView's, where only the
    // destructive actions confirm — carries them for every row and gates them
    // on a property instead.
    //
    // Measured, and the reason this is here: without the gate the keyboard read
    // *every* row of a group as hold-to-confirm, so a press armed a hold and the
    // release only ended it. `primaryAction` was never reached and Enter on the
    // power, screenshot and screen-record option lists did nothing at all, while
    // the pointer — which gates its own press on `row.confirm` — worked.
    //
    // `!== false` rather than `=== true`, so the components that are always a
    // hold (HoldToConfirmButton) need declare nothing. Same shape as
    // isInertItem's question about `interactive`.
    function isHoldItem(item) {
        return item !== null
            && item.holdEnabled !== false
            && typeof item.beginHold === "function"
            && typeof item.endHold === "function";
    }

    // Optional long-press action. Common buttons opt in with
    // longClickEnabled; raw MouseAreas set the same property on the area when
    // they define an onLongClicked handler
    function hasLongAction(item) {
        return item !== null
            && item.longClickEnabled === true
            && typeof item.longClicked === "function";
    }

    // Whether a ring target is one of the controls that has opted out of being
    // pressed: `interactive: false` on IconButton, ToggleButton, ControlToggle
    // or ControlSlider — a tool that is not installed, hardware that is absent,
    // a flag nothing applies yet.
    //
    // **The keyboard has to ask, because those components cannot answer for
    // it.** `interactive` gates a control's own `MouseArea` on `visible`
    // (DI-008), which stops the *pointer* and nothing else: the keyboard
    // reaches a target by calling `clicked()` on it directly, and a signal
    // emitted from outside never passes through the area that was supposed to
    // be the gate. So a dead control answered Enter while refusing the mouse.
    //
    // It matters now in a way it did not before. The control centre's header is
    // six action buttons, three of which go non-interactive on a machine
    // without grim, wf-recorder, pw-record or hyprpicker — and the ring walks
    // every one of them, deliberately, because a control that cannot be used is
    // the one control that can *say why* and that is worth reading with the
    // keyboard. Walking them was always right; firing them was not.
    //
    // Asked here rather than fixed in each component, which is the same
    // argument ControlToggle's own `clicked`/`activated` split makes from the
    // other side: one place for the rule, so the pointer and the keyboard
    // cannot disagree. ControlToggle keeps its split as well and is simply
    // guarded twice — the keyboard stops before it, and it swallows what gets
    // through. A raw `MouseArea` has no `interactive` property at all, so this
    // reads `undefined` for one and leaves it alone.
    function isInertItem(item) {
        return item !== null && item.interactive === false;
    }

    function primaryAction(item) {
        if (!item || island.isInertItem(item))
            return;

        IslandService.interact();

        if (item instanceof MouseArea)
            item.clicked(null);
        else if (typeof item.clicked === "function")
            item.clicked();
        else if (typeof item.held === "function")
            item.held();
    }

    // Right click / context menu: Shift+Enter, Shift+Space or the Menu key
    function secondaryAction(item) {
        if (!item || island.isInertItem(item))
            return;

        // A second action hands the keyboard to whatever it opened — the mic
        // slider's second action *is* "open the input list" — so a slider that
        // was engaged gives the arrow keys back here. Without this, walking
        // into the list the user just opened would move the level instead.
        engagedItem = null;

        IslandService.interact();
        if (typeof item.rightClicked === "function")
            item.rightClicked();

        Qt.callLater(function() { island.refreshSelection(false); });
    }

    // Middle click: Ctrl+Enter or Ctrl+Space
    function middleAction(item) {
        if (!item || island.isInertItem(item))
            return;

        // Same reasoning as secondaryAction: a modifier action is the end of
        // whatever mode the plain keys were in
        engagedItem = null;

        IslandService.interact();
        if (typeof item.middleClicked === "function")
            item.middleClicked();

        Qt.callLater(function() { island.refreshSelection(false); });
    }

    // Long press: holding Enter/Space past longPressDelay. Hold-to-confirm
    // buttons have their own held signal and are armed on press instead
    function longAction(item) {
        if (!item || island.isInertItem(item))
            return;

        IslandService.interact();
        if (typeof item.longClicked === "function")
            item.longClicked();
        else if (typeof item.held === "function")
            item.held();

        Qt.callLater(function() { island.refreshSelection(false); });
    }

    // Stop an in-flight keyboard press: used when the view or target changes,
    // focus is lost, or the island hides
    function cancelSelectionPress() {
        longPressTimer.stop();

        if (isHoldItem(pressedItem))
            pressedItem.endHold();

        pressedItem = null;
        selectionKeyDown = false;
        selectionLongFired = false;
        selectionModifierFired = false;

        // `engaged` already requires the engaged item to be the selection, so
        // a ring move disengages whether or not this runs; dropping the
        // reference as well keeps a dead item from being held alive by it
        engagedItem = null;
    }

    function beginSelectionPress() {
        cancelSelectionPress();

        const item = selectedItem;

        // A control that has opted out of being pressed must not arm a hold
        // either — see isInertItem. Checked at the press rather than only at
        // the release, so a dead destructive row never starts filling.
        if (!item || island.isInertItem(item))
            return;

        pressedItem = item;
        selectionKeyDown = true;
        IslandService.interact();

        if (isHoldItem(item)) {
            item.beginHold();
            return;
        }

        if (hasLongAction(item))
            longPressTimer.restart();
    }

    function releaseSelection() {
        if (!selectionKeyDown)
            return;

        longPressTimer.stop();

        const item = pressedItem;
        const longFired = selectionLongFired;

        pressedItem = null;
        selectionKeyDown = false;
        selectionLongFired = false;

        if (isHoldItem(item))
            item.endHold();
        else if (!longFired)
            primaryAction(item);

        // A submenu or tray toggle can replace the target list; refresh once
        // the handler has finished so the ring follows the new contents
        Qt.callLater(function() { island.refreshSelection(false); });
    }

    function handleKey(event) {
        if (!keyboardActive)
            return;

        // The launcher handles its own keys, in LauncherView. It normally
        // never gets this far — its text field holds focus, so keyHandler sees
        // nothing — but if focus ever landed back here with the launcher still
        // up, the island's navigation would be driving a surface that is not
        // showing a ring: Up/Down would silently cycle views behind it.
        if (IslandService.launcherOpen)
            return;

        switch (event.key) {
        case Qt.Key_Left:
            if (!adjustSelection(-1))
                moveDirection(-1, 0);
            break;
        case Qt.Key_Right:
            if (!adjustSelection(1))
                moveDirection(1, 0);
            break;
        // Tab moves the ring whatever is selected, including out of a slider
        // that is holding the arrow keys.
        //
        // An engaged continuous control takes all four arrows (see
        // adjustSelection), which leaves nothing to step between the panel's
        // controls with — so Tab does it, which is the key that means exactly
        // that everywhere else. It is free to take: the only other surface
        // that wants Tab is the launcher, whose text field holds focus and so
        // never reaches this handler at all. It was the *only* way out of a
        // slider before Enter became the way into one, which is the trap that
        // fixed.
        case Qt.Key_Tab:
            moveSelection(1);
            break;
        case Qt.Key_Backtab:
            moveSelection(-1);
            break;
        // Up/Down cycle views, except on the ring surfaces that have a vertical
        // axis of their own: an icon's menu, where they are the list, and the
        // control centre and the clock panel, where they are a direction on the
        // panel (see moveDirection). Nothing is lost by taking them — a surface
        // that owns the pill makes cycling inert anyway (IslandService.cycle()
        // returns on morphOpen), so these keys were already dead while one was
        // up.
        //
        // An *engaged* slider claims them first, before either reading: on a
        // continuous control an arrow key means "move the value", which is
        // what it means on a slider everywhere else. Merely selected is not
        // enough — see adjustSelection for why that was a trap.
        case Qt.Key_Up:
            if (adjustSelection(1))
                break;
            // The notification centre is a column of cards, so the arrows walk
            // it. Asked before the clock panel and the view cycle because the
            // centre *replaces* whatever was showing: paging a clock panel or
            // cycling a view nobody can see, under a surface that has a list of
            // its own, is the one reading of Up these keys must not have.
            if (island.notificationOpen) {
                moveDirection(0, -1);
                break;
            }
            // The clock panel is a direction on the surface, exactly as the
            // control centre is, and it has not always been: Up/Down used to
            // move its *pager*. That made its pages reachable and everything on
            // them unreachable — you could arrive at the alarms and then not
            // select a single alarm, and the same was true of the calendar's
            // days and the timer's presets. The panel grew a tab rail you can
            // aim at (ClockTabs) so these keys could go back to the page; the
            // wheel still pages it.
            if (IslandService.menuOpen || IslandService.controlOpen
                    || IslandService.clockOpen)
                moveDirection(0, -1);
            else
                IslandService.cycleUp();
            break;
        case Qt.Key_Down:
            if (adjustSelection(-1))
                break;
            if (island.notificationOpen) {
                moveDirection(0, 1);
                break;
            }
            if (IslandService.menuOpen || IslandService.controlOpen
                    || IslandService.clockOpen)
                moveDirection(0, 1);
            else
                IslandService.cycle();
            break;
        case Qt.Key_Return:
        case Qt.Key_Enter:
        case Qt.Key_Space:
            // Auto-repeat must not restart a hold or click a button over and
            // over while the key is held
            if (!event.isAutoRepeat) {
                if (event.modifiers & Qt.ShiftModifier) {
                    selectionModifierFired = true;
                    secondaryAction(selectedItem);
                } else if (event.modifiers & Qt.ControlModifier) {
                    selectionModifierFired = true;
                    middleAction(selectedItem);
                } else if (toggleEngagement()) {
                    // A continuous control: Enter stepped into it (or back
                    // out), and the arrow keys are now its own. Nothing is
                    // lost by taking the key — a slider's `clicked` ignores
                    // the ring's activation on purpose, because Enter must not
                    // jump the value to wherever the pointer happens to be
                    // sitting, so Enter on one did nothing at all before this.
                    //
                    // The release is consumed with it, through the same flag a
                    // modifier press uses: it must not also fire the primary
                    // action.
                    selectionModifierFired = true;
                } else {
                    beginSelectionPress();
                }
            }
            break;
        case Qt.Key_Menu:
        case Qt.Key_MenuKB:
        case Qt.Key_MenuPB:
            if (!event.isAutoRepeat)
                secondaryAction(selectedItem);
            break;
        case Qt.Key_F10:
            if (!(event.modifiers & Qt.ShiftModifier))
                return;
            if (!event.isAutoRepeat)
                secondaryAction(selectedItem);
            break;
        case Qt.Key_Backspace:
            cancelSelectionPress();
            // Backspace is back: one level out of whatever the island is
            // showing, and a close once there is nothing behind it. The
            // pointer's equivalent is a right click on the dim backdrop, which
            // makes this same call — see IslandDim.
            if (!IslandService.back())
                IslandService.hide();
            break;
        case Qt.Key_Escape:
            // Stepping back out of a slider is the one thing Escape does
            // before anything else. An engaged control has the arrow keys, so
            // it is a mode the user is in, and the key that leaves a mode must
            // leave that one too — Enter is the other way out, and taking the
            // whole island away instead would be a surprise on the key you
            // reach for to get *out of the slider*. It is also free: Escape
            // did nothing here that this now defers by one press.
            if (island.engaged) {
                island.engagedItem = null;
                IslandService.interact();
                break;
            }

            cancelSelectionPress();
            // An expansion inside the control centre — a device list under a
            // slider, a control's own level over the page — is the one thing
            // Escape dismisses instead of closing the island.
            //
            // Escape is otherwise a close, immediately and from any depth —
            // two keys that both walked the stack, one closing at the bottom
            // and one stopping dead there, is what made leaving the island
            // feel different depending on which surface you were in and which
            // key you reached for. That rule stands; this is a deliberate
            // exception to it, and it is narrow on purpose.
            //
            // The reason it has to be one: an inline expansion is a *menu*,
            // and Escape dismissing the menu you just opened — without taking
            // the panel behind it — is what the key means wherever a menu
            // exists. Neither is an island surface. They are content inside
            // one, so "any depth" never described them; losing the whole panel
            // to a key that was reaching for the list would be the surprise
            // here, not the exception.
            //
            // Backspace reaches the same place through IslandService.back(),
            // so the two keys that mean "leave this" agree about where an
            // expansion sits in the stack.
            if (IslandService.controlOpen && ControlService.inlineOpen) {
                ControlService.closeInline();
                IslandService.interact();
                break;
            }

            IslandService.hide();
            break;
        default:
            return;
        }

        event.accepted = true;
    }

    // Releasing Enter/Space ends a keyboard hold or fires the primary click
    // after a short press; a modifier press consumes the release without also
    // firing the primary action
    function handleKeyRelease(event) {
        if (!keyboardActive)
            return;

        switch (event.key) {
        case Qt.Key_Return:
        case Qt.Key_Enter:
        case Qt.Key_Space:
            if (!event.isAutoRepeat) {
                if (selectionModifierFired)
                    selectionModifierFired = false;
                else
                    releaseSelection();
            }
            break;
        default:
            return;
        }

        event.accepted = true;
    }

    anchors.top: true
    // Always mapped so the island area can catch hover while hidden
    visible: true
    implicitWidth: maxWidth
    // The window covers from the very top of the screen so the hover strip
    // can sit at y 0-4; the pill keeps its gap below it, and the alert
    // stack lives under the pill — taking the pill's spot while the island
    // is hidden and pushed down while it shows. shadowRoom is reserved
    // under both for their drop shadows
    //
    // The height reads the stack's target height, never its animated
    // height: resizing a Wayland window per animation frame forces a
    // buffer resync with the compositor on every frame, which stutters
    // everything the window shows. The surface jumps to its new size once
    // per stack change and the open/close motion plays out inside it.
    // maxPillHeight reserves the tallest pill state up front so view and media
    // morphs never resize the surface either — and it already includes the
    // notification centre's full height, so the stack terms must measure from
    // their own tops rather than adding the surface a second time
    // (DI-003/DI-010).
    //
    // The stack terms use the open-state tops, which are always the lower of
    // the two, so the reservation does not change when the island opens or
    // closes — the stacks slide inside the room already reserved for them.
    //
    // An empty stack contributes nothing. It still *has* a top, and adding
    // shadowRoom to it reserved 40px of room for cards that do not exist: with
    // the alert stack empty that term came to `8 + 660 + 12 + 40` = 720 the
    // moment the notification centre opened, so opening the centre resized the
    // layer surface by 12px for no reason at all — a DI-003 jolt with no
    // content behind it.
    //
    // The status view's meter tooltips get their *own* term rather than being
    // folded into one reservation with the shadow. They used to share a
    // `reservedRoom = max(shadowRoom, statusTooltipRoom)` that was added on top
    // of maxPillHeight — so the 120px of tooltip room was reserved underneath
    // the notification panel too, even though a tall panel and the status
    // view's tooltips can never be on screen at once. That stacking is what
    // capped how tall the notification centre could be (DI-037).
    //
    // Clamped to the display: a layer surface taller than the screen is
    // meaningless and the compositor will happily accept one.
    implicitHeight: Math.min(island.screenHeight, Math.max(
        // the tallest panel, plus room for its shadow
        Config.outerGap + island.maxPillHeight + island.shadowRoom,
        // the status view, plus room for the tooltips that hang below it
        Config.outerGap + island.statusPillHeight + island.statusTooltipRoom,
        // the floating toast stack, wherever it currently starts
        island.toastStackHeight > 0
            ? island.toastStackTop + island.toastStackHeight + island.shadowRoom
            : 0,
        // the alert stack, below the toasts
        alertStack.targetContentHeight > 0
            ? island.alertStackTop + alertStack.targetContentHeight
                + island.shadowRoom
            : 0))
    margins.top: 0
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore

    // Above the dim backdrop (WlrLayer.Top) while it shows, and above normal
    // windows the rest of the time
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "cosmos-island"

    // A user pin takes the keyboard so the arrow keys and Enter drive the
    // island; unpinned and critical auto-opens leave focus alone
    // Three-way, and each case is deliberate:
    //
    //  - Exclusive while the island was opened from the keyboard, so the
    //    arrow keys work immediately with no click to grant focus. Costs the
    //    pointer: Exclusive suppresses pointer delivery for the whole client.
    //  - OnDemand whenever the island is merely on screen. The compositor
    //    grants focus on click, which is exactly the gesture that also commits
    //    the island — so clicking it gives the keyboard *and* keeps the mouse
    //    (measured: after one click, arrow keys move the ring while hover and
    //    tooltips keep working).
    //  - None while there is nothing to click, so the resting 4px strip can
    //    never take focus.
    //
    // OnDemand has to be in place *while the notch is showing*, not just once
    // the island is open: the click on the notch is the click the compositor
    // grants focus for, and if the surface is still `None` at that moment the
    // grant never happens and the arrow keys stay dead until something else
    // nudges focus. OnDemand does not take the keyboard on hover — the
    // compositor only acts on a click — so exposing it this early costs
    // nothing.
    WlrLayershell.keyboardFocus: island.wantsExclusiveFocus
        ? WlrKeyboardFocus.Exclusive
        : (IslandService.shown || island.notchVisible)
            ? WlrKeyboardFocus.OnDemand
            : WlrKeyboardFocus.None

    // Publish observed focus so IslandDim — a separate window — can dim only
    // when the keyboard is genuinely captured
    Binding {
        target: IslandService
        property: "keyboardHeld"
        value: island.keyboardActive
    }

    // While hidden the island's input region is just a 4px strip at the
    // very top of the screen so it doesn't block the UI below; whenever the
    // island is visible (peeked or open) it covers the whole island so
    // hovering it keeps the island and its view state up. The toast and alert
    // stacks each add their own card-sized region so their cards are
    // hoverable, clickable and swipeable while everything around them passes
    // through — the toast stack needs its own because it is no longer inside
    // the pill, so the pill's region no longer covers it (DI-041).
    mask: Region {
        // Track the actual items rather than copying their animated geometry
        // into a compositor region by hand: a hand-rolled x/y/width/height
        // binding only commits a new native input region when Quickshell
        // notices the Region's own properties change, and that notification
        // path does not reliably fire on every pill-resize frame, leaving a
        // stale input region that lags behind the pill's current width.
        // Region{item:...} tracks the item's geometry directly and updates
        // the committed region on every geometry change.
        Region { item: hoverCatcher }
        Region { item: toastStack }
        Region { item: alertStack }
    }

    IpcHandler {
        target: "island"

        function display(): void { IslandService.show(); }
        function hide(): void { IslandService.hide(); }
        function toggle(): void { IslandService.toggle(); }
        // Flip which way scrolling cycles, for trying both without an edit.
        // Config.scrollInvertCycle is the value it starts at.
        function scrollInvert(on: bool): void { island.scrollInvert = on; }
        function scrollInvertTouchpad(on: bool): void {
            island.scrollInvertTouchpad = on;
        }
        function isScrollInverted(): bool { return island.scrollInvert; }
        function isScrollInvertedTouchpad(): bool {
            return island.scrollInvertTouchpad;
        }
        function cycle(): void { IslandService.cycle(); }
        function peek(name: string, ms: int): void { IslandService.peek(name, ms); }
        function interact(): void { IslandService.interact(); }
        function cycleScroll(direction: int): void { IslandService.cycleScroll(direction); }
        // The gesture, not the primitive: back one level, and close once
        // there is nothing behind the island — so a script, Backspace and a
        // background click all do the same thing
        function back(): void {
            if (!IslandService.back())
                IslandService.hide();
        }
        function expandMedia(): void { IslandService.expandMedia(); }
        function collapseMedia(): void { IslandService.collapseMedia(); }
        // The status view is otherwise reachable only by clicking the compact
        // status indicator, which leaves it untestable from a script. Mirrors
        // expandMedia/collapseMedia, which exist for the same reason.
        function openStatus(): void { IslandService.openStatus(); }
        function toggleStatus(): void { IslandService.toggleStatus(); }
        function closeStatus(): void { IslandService.statusOpen = false; }
        // The control centre, for the same reason: it is otherwise reachable
        // only by clicking the compact connectivity indicator. The panel's own
        // internals — which slider has its device list out — are the `control`
        // target's (see ControlService).
        function openControl(): void { IslandService.openControl(); }
        function closeControl(): void { IslandService.closeControl(); }
        function toggleControl(): void { IslandService.toggleControl(); }
        // The assistant, for the same reason again: it is otherwise reachable
        // only by clicking the button in the control centre's header.
        function openAgent(): void { IslandService.openAgent(); }
        function closeAgent(): void { IslandService.closeAgent(); }
        function toggleAgent(): void { IslandService.toggleAgent(); }
        function mediaDebug(): string {
            return JSON.stringify({
                expanded: IslandService.mediaExpanded,
                player: MediaService.player ? MediaService.player.dbusName : null,
                playing: MediaService.playing,
                cavaActive: CavaService.active,
                cavaConfig: CavaService.configPath,
                cavaFrames: CavaService.frames,
                cavaLine: CavaService.lastLine,
                cavaValues: CavaService.values
            });
        }
        function isShown(): bool { return IslandService.shown; }
        function activeView(): string { return IslandService.view; }
    }

    // The omni launcher. Its own target rather than more functions on `island`
    // because it is what the keybinds call, and `launcher toggle` is the name
    // they have always called — the separate launcher window this replaced
    // owned the same target, so the binds did not have to change names when
    // the launcher moved inside the island.
    IpcHandler {
        target: "launcher"

        // Tap Super: the base view, which lists the modes
        function toggle(): void { IslandService.toggleLauncher(""); }
        // Apps directly, for scripts; the Super+Space bind uses toggleMode
        function toggleApps(): void { IslandService.toggleLauncher("apps"); }

        // What the per-mode Super+<prefix> binds call. The same mode again
        // closes the launcher; a different one replaces the mode showing
        // instead of closing and reopening.
        function toggleMode(name: string): void {
            const id = LauncherService.modeById(name) !== null ? name : "";

            if (id !== "" && IslandService.launcherOpen
                    && LauncherService.mode === id) {
                IslandService.closeLauncher();
                return;
            }

            IslandService.openLauncher(id, true);
        }

        function open(): void { IslandService.openLauncher("", true); }
        // Back one level: a previous mode, else the island, else off screen
        function close(): void { IslandService.closeLauncher(); }
        // The exit an activation takes — always off screen. Exposed so the
        // two can be told apart from a script without launching something,
        // the same reason openStatus/closeStatus exist.
        function finish(): void { IslandService.finishLauncher(); }

        // Open directly into a named mode without toggling, for scripting.
        // An unknown name falls back to the base view.
        function mode(name: string): void {
            IslandService.openLauncher(
                LauncherService.modeById(name) !== null ? name : "", true);
        }

        // Take the selected row's action, as Enter and Shift+Enter do.
        // Exposed for the same reason `finish` is: it is the only way to drive
        // a row from a script, and the actions that leave the shell entirely —
        // typing an emoji through wtype, promoting a clip — cannot be observed
        // any other way.
        function activate(): void { LauncherService.activate(); }
        function activateSecondary(): void { LauncherService.activateSecondary(); }

        // Move the selection, so a script can reach a row other than the first
        function select(index: int): void { LauncherService.select(index); }

        // Type into the field without a keyboard. Goes through the same
        // setQuery the TextInput calls, so the prefixes still work — `query
        // "=1+1"` enters the calculator exactly as typing it would.
        function query(text: string): void { LauncherService.setQuery(text); }

        function state(): string {
            return JSON.stringify({
                open: IslandService.launcherOpen,
                mode: LauncherService.mode,
                // The launcher's whole back stack, which is otherwise
                // unanswerable from outside: the dictionary's entry panel is
                // the one level inside a mode, and `rootMode` is where one
                // Backspace lands from any other mode
                entryOpen: LauncherService.entryOpen,
                rootMode: LauncherService.rootMode,
                query: LauncherService.query,
                selected: LauncherService.selectedIndex,
                count: LauncherService.count,
                window: LauncherService.windowStart,
                modeReady: LauncherService.modeReady,
                // Why an empty list is empty, which is otherwise the hardest
                // thing to tell apart from a script
                emptyReason: LauncherService.emptyReason,
                emojiLoaded: EmojiService.loaded,
                emojiCount: EmojiService.entries.length,
                emojiUnavailable: EmojiService.unavailable,
                // What came of the last emoji typed. There is nowhere else to
                // look: wtype runs after the launcher has closed, so the
                // surface that could have reported the failure is gone by
                // then. -1 means nothing has been typed yet this session.
                emojiTyped: EmojiService.lastTyped,
                emojiTypeExit: EmojiService.lastTypeExit,
                emojiTypeError: EmojiService.lastTypeError,
                // The dictionary mode's lookup, which is the one mode whose
                // rows arrive after the keystroke that asked for them: this
                // is how "the subprocess is still out" is told apart from
                // "the word has no entry" from a script. `dictionary state`
                // has the rest of it.
                dictionaryWord: DictionaryService.asked,
                dictionaryBusy: DictionaryService.busy,
                dictionarySenses:
                    DictionaryService.definitions(DictionaryService.asked).length,
                dictionaryUnavailable: DictionaryService.unavailable,
                // The entry panel, which is the one surface in the launcher
                // that is neither a row nor a cell: "" for both when the list
                // is what is showing
                entryWord: LauncherService.entryWord,
                entryPos: LauncherService.entryPos,
                entryShown: LauncherService.entrySenses.length,
                pathExecutables: CommandService.executables.length,
                windowRows: WindowsService.windows.length,
                // The keybinds mode reads Hyprland's live bind table, so this
                // is how "the cheatsheet is empty because hyprctl said
                // nothing" is told apart from "because nothing matched" — the
                // same distinction windowRows draws for the switcher.
                bindRows: BindsService.binds.length,
                clipHistory: ClipboardService.history.length,
                clipUnavailable: ClipboardService.unavailable,
                // The image index behind the clipboard thumbnails, which has
                // no other way of being seen: it is a file clipcat owns, read
                // in a format this does not control, so "did it parse and how
                // much of it" is the first question when a thumbnail is missing
                clipIndexReadable: ClipboardService.indexReadable,
                clipImages: Object.keys(ClipboardService.images).length,
                inputFocused: launcherView.inputFocused,
                keyboardActive: island.keyboardActive
            });
        }
    }

    // The applications view's icons and the menus behind them. Its own target
    // for the same reason the launcher has one: a menu is otherwise reachable
    // only by right-clicking an icon, which leaves the whole surface
    // untestable from a script — and a menu is exactly the thing you want to
    // read back rather than squint at, since what an application publishes is
    // invisible from the outside (an empty menu and a menu that never
    // answered look identical).
    IpcHandler {
        target: "menu"

        // What the tray is holding, with the two flags that decide what a
        // click on each one does
        function trayItems(): string {
            const items = SystemTray.items.values;
            const out = [];

            for (let i = 0; i < items.length; i++) {
                const item = items[i];
                out.push({
                    index: i,
                    id: item.id,
                    title: item.title,
                    hasMenu: item.hasMenu,
                    onlyMenu: item.onlyMenu
                });
            }

            return JSON.stringify(out);
        }

        // What the pins row is holding, and how many actions each one's menu
        // will have beyond Open
        function pins(): string {
            const entries = Config.pinnedApps;
            const out = [];

            for (let i = 0; i < entries.length; i++) {
                const entry = entries[i];
                out.push({
                    index: i,
                    id: entry.id,
                    name: entry.name,
                    actions: (entry.actions ?? []).length
                });
            }

            return JSON.stringify(out);
        }

        // Open a tray item's menu, the same call a right click on its icon
        // makes.
        //
        // The island is opened first if it is not already: a menu is only ever
        // *clicked* into on an island that is already showing the icon, so the
        // service functions take that for granted, while a script can ask from
        // anywhere — and a menu set on a hidden island would leave `view`
        // reporting a surface nothing can see.
        function tray(index: int): void {
            const items = SystemTray.items.values;
            if (index < 0 || index >= items.length)
                return;

            if (!IslandService.shown)
                IslandService.commit(false);

            IslandService.openTrayMenu(items[index]);
        }

        // Open a pinned application's menu, likewise
        function app(index: int): void {
            const entries = Config.pinnedApps;
            if (index < 0 || index >= entries.length)
                return;

            if (!IslandService.shown)
                IslandService.commit(false);

            IslandService.openAppMenu(entries[index]);
        }

        function close(): void { IslandService.closeMenu(); }

        // Back one level inside the menu. The island's own `back` does this
        // too and then leaves the menu; this one stops at the root, so a
        // script can tell the two steps apart.
        function up(): bool { return IslandService.leaveMenu(); }

        // What the surface is currently showing, row by row. `row` indexes the
        // visible window, which is what the rows on screen are.
        function entries(): string {
            const rows = menuView.rows;
            const out = [];

            // Through the view's own accessors, so this reports what the rows
            // actually render rather than reaching into one source's property
            // names — the two sources do not share them
            for (let i = 0; i < rows.length; i++) {
                const row = rows[i];
                out.push({
                    row: i,
                    text: menuView.rowText(row),
                    enabled: menuView.rowEnabled(row),
                    separator: menuView.isSeparator(row),
                    children: menuView.rowSubmenu(row),
                    // The check/radio glyph the row is wearing, "" for a row
                    // that is not checkable
                    state: menuView.rowState(row)
                });
            }

            return JSON.stringify({
                open: IslandService.menuOpen,
                kind: IslandService.menuKind,
                title: menuView.title,
                depth: IslandService.menuPath.length,
                // What the application published, next to what is left after
                // redundant separators are dropped — so "where did that entry
                // go?" is answerable without reading the source
                published: menuView.published.length,
                total: menuView.entries.length,
                window: menuView.windowStart,
                rows: out
            });
        }

        // Activate a visible row: a submenu is walked into, an action is
        // triggered. Deliberately the view's own handler rather than a second
        // implementation of what a click means.
        function activate(row: int): void {
            const rows = menuView.rows;
            if (row < 0 || row >= rows.length)
                return;

            menuView.activate(rows[row]);
        }

        // Scroll the visible window through a long menu
        function scroll(delta: int): void { menuView.scrollBy(delta); }
    }

    // Runtime introspection over IPC. Read-only, and deliberately not an Item
    // so it can never take part in input delivery — see IslandDebug.qml
    IslandDebug {
        sceneRoot: island.contentItem

        // Walks the live surface rather than reading `keyboardItems` back, so
        // the answer does not depend on the island holding the keyboard at the
        // time — see the note on `ring()` in IslandDebug.
        describeRing: function() {
            const items = [];
            const viewRoot = island.activeViewRoot();

            if (viewRoot)
                island.collectKeyboardItems(viewRoot, items);

            const out = [];
            for (let i = 0; i < items.length; i++) {
                const item = items[i];
                const p = item.mapToItem(pill, 0, 0);

                out.push({
                    i: i,
                    kind: String(item).split("(")[0].split("_QML")[0],
                    x: Math.round(p.x), y: Math.round(p.y),
                    w: Math.round(item.width), h: Math.round(item.height),
                    label: item.label !== undefined ? String(item.label) : "",
                    // The ring's own opt-ins, so a target that is in the walk
                    // but behaves oddly can be told from one that opted out
                    adjust: typeof item.keyboardAdjust === "function",
                    scrolls: typeof item.keyboardScroll === "function",
                    selected: item === island.selectedItem
                });
            }

            return {
                view: IslandService.view,
                spatial: viewRoot !== null && viewRoot.keyboardSpatial === true,
                selected: island.selectedIndex,
                engaged: island.engaged,
                targets: out
            };
        }

        describeState: () => ({
            view: IslandService.view,
            shown: IslandService.shown,
            committed: IslandService.committed,
            keyboardFirst: IslandService.keyboardFirst,
            keyboardHeld: IslandService.keyboardHeld,
            focusSettled: island.focusSettled,
            exclusiveFocus: island.wantsExclusiveFocus,
            wantsKeyboard: island.wantsKeyboard,
            hovered: IslandService.hovered,
            // The three things that hold the island open against its idle
            // countdown. Worth reporting: "why did this close on its own?" is
            // otherwise unanswerable without adding a probe each time.
            forceVisible: IslandService.forceVisible,
            heldOpen: IslandService.heldOpen,
            peekOpened: IslandService.peekOpened,
            pillOpen: island.pillOpen,
            window: {
                w: Math.round(island.width), h: Math.round(island.height),
                ih: Math.round(island.implicitHeight),
                screenH: island.screen ? island.screen.height : -1,
                dpr: island.screen ? island.screen.devicePixelRatio : -1
            },
            panel: {
                x: Math.round(pill.x), y: Math.round(pill.y),
                w: Math.round(pill.width), h: Math.round(pill.height),
                radius: Math.round(pill.radius), clip: pill.clip
            },
            inputRegion: {
                x: Math.round(hoverCatcher.x), y: Math.round(hoverCatcher.y),
                w: Math.round(hoverCatcher.width), h: Math.round(hoverCatcher.height)
            },
            heights: {
                pill: island.pillHeight,
                maxPill: island.maxPillHeight,
                reservedPill: island.reservedPillHeight,
                notificationSurface: island.notificationSurfaceHeight,
                panelReserved: island.panelReservedHeight,
                stacksTop: island.stacksTop,
                stacksLift: island.stacksLift,
                toastStackTop: island.toastStackTop,
                toastStackHeight: island.toastStackHeight,
                // The live stack height next to the reservation above. The
                // two are deliberately different things — cards animate
                // their own exit inside room that was reserved once — so
                // "did that resize the surface per frame?" is answerable
                // without reading the source (DI-003)
                toastStackLive: Math.round(toastStack.height),
                alertStackTop: island.alertStackTop,
                alertTarget: alertStack.targetContentHeight
            },
            conveyor: { value: island.conveyor, target: island.conveyorTarget },
            keyboard: {
                active: island.keyboardActive,
                // Whether the *compositor* has given this surface the
                // keyboard, as distinct from whether anything inside it holds
                // Qt focus. Without both, "the island is deaf" has two very
                // different causes that look identical: a request the
                // compositor refused, and a request it granted to a window
                // with no focus item in it.
                windowActive: keyHandler.Window.active === true,
                attempts: island.focusAttempts,
                settled: island.focusSettled,
                exclusive: island.wantsExclusiveFocus,
                selected: island.selectedIndex,
                targets: island.keyboardItems.length,
                // Whether the arrow keys are moving the ring or a value. A
                // mode with one visible sign (a heavier ring) and no other
                // way to observe it is a mode a probe cannot verify.
                engaged: island.engaged,
                engageable: island.canEngage(island.selectedItem),
                // Which item inside the island holds Qt focus. The two are
                // mutually exclusive, and telling them apart is the whole
                // question when the launcher appears to be dropping keys
                focus: launcherView.inputFocused ? "launcherInput"
                     : keyHandler.activeFocus ? "keyHandler" : "none",
                // The ring's own geometry. Its radius is the target's when the
                // target declares one and a guess from its proportions
                // otherwise, and the guess is wrong for anything wide with a
                // modest corner — so "why is the outline a capsule?" is
                // answerable without reading the binding.
                ring: {
                    shown: selectionRing.visible,
                    w: Math.round(selectionRing.width),
                    h: Math.round(selectionRing.height),
                    radius: Math.round(selectionRing.ringRadius * 10) / 10,
                    declared: island.selectedItem !== null
                        && typeof island.selectedItem.keyboardRadius === "number"
                }
            },
            launcher: {
                open: IslandService.launcherOpen,
                mode: LauncherService.mode,
                query: LauncherService.query,
                count: LauncherService.count,
                selected: LauncherService.selectedIndex,
                window: LauncherService.windowStart,
                panelShape: island.panelShape,
                cornerMorph: Math.round(pill.cornerMorph * 100) / 100
            },
            // The icon rows and the menu surface over them. `published` is
            // what the source handed over, next to the rows left after
            // redundant separators are dropped — and it is the one thing you
            // cannot see from outside when a menu comes up empty: a menu that
            // never answered and one that is genuinely empty look identical
            // on screen.
            menu: {
                trayOpen: IslandService.trayOpen,
                kind: IslandService.menuKind,
                of: IslandService.menuOpen ? menuView.title : "",
                depth: IslandService.menuPath.length,
                published: menuView.published.length,
                entries: menuView.entries.length,
                rows: menuView.rows.length,
                window: menuView.windowStart
            },
            notchVisible: island.notchVisible,
            tooltip: {
                // null source means no tooltip is being requested
                active: TooltipService.source !== null,
                text: TooltipService.text,
                rich: TooltipService.content !== null,
                suppressed: overlayLayer.suppressed,
                shown: overlayLayer.visibleNow,
                measured: overlayLayer.measured
            },
            scroll: {
                invertWheel: island.scrollInvert,
                invertTouchpad: island.scrollInvertTouchpad,
                lastWheel: island.lastWheel
            }
        })

        describeSurfaces: () => ({
            conveyor: {
                visible: slotLayer.visible, enabled: slotLayer.enabled,
                opacity: Math.round(slotLayer.opacity * 100) / 100
            },
            media: {
                visible: mediaView.visible, enabled: mediaView.enabled,
                opacity: Math.round(mediaView.opacity * 100) / 100
            },
            notification: {
                visible: notificationView.visible, enabled: notificationView.enabled,
                opacity: Math.round(notificationView.opacity * 100) / 100
            },
            slots: {
                default: defaultSlot.distance,
                recording: recordingSlot.distance, status: statusSlot.distance,
                workspaces: workspacesSlot.distance,
                applications: applicationsSlot.distance,
                speech: speechSlot.distance, clock: clockSlot.distance,
                launcher: launcherSlot.distance, menu: menuSlot.distance,
                control: controlSlot.distance, agent: agentSlot.distance
            },
            slotShown: {
                default: defaultSlot.shown,
                recording: recordingSlot.shown, status: statusSlot.shown,
                workspaces: workspacesSlot.shown,
                applications: applicationsSlot.shown,
                speech: speechSlot.shown, clock: clockSlot.shown,
                launcher: launcherSlot.shown, menu: menuSlot.shown,
                control: controlSlot.shown, agent: agentSlot.shown
            },
            activeSlot: {
                width: island.activeSlotWidth,
                height: island.activeSlotHeight,
                padding: island.pillHorizontalPadding
            }
        })
    }

    // System metrics poll while the island is open, on any view.
    //
    // This gate used to live in StatusView and read
    // `shown && view === "status"`, which made the status view responsible for
    // whether the whole shell collected stats. There are two consumers now —
    // the status meters and the status indicator's overview tooltip, which is
    // on the default view — so the island owns the question of whether anyone
    // can see them. Polling is 2s and only runs while the island is up.
    Binding {
        target: SystemStats
        property: "active"
        value: IslandService.shown
    }

    // Focus holder for keyboard navigation; it has no mouse handlers so
    // clicks still reach the pill underneath
    Item {
        id: keyHandler

        anchors.fill: parent
        // Always the focus item *within* the window, so activeFocus reflects
        // whether the compositor gave this surface the keyboard — which is
        // what island.keyboardActive reads. Gating this on our own flag would
        // make the flag define the answer instead of observing it.
        focus: true

        Keys.onPressed: event => island.handleKey(event)
        Keys.onReleased: event => island.handleKeyRelease(event)
    }

    // Turns a held Enter/Space into a long press for targets that opt in
    Timer {
        id: longPressTimer

        interval: island.longPressDelay
        repeat: false

        onTriggered: {
            if (!island.selectionKeyDown || !island.pressedItem)
                return;

            island.selectionLongFired = true;
            island.longAction(island.pressedItem);
        }
    }

    // Keeps the open geometry through the close fade, then parks the pill
    // while it is invisible
    Timer {
        id: pillClose

        interval: Config.animationDuration + 20
        repeat: false

        onTriggered: {
            if (!IslandService.shown)
                island.pillOpen = false;
        }
    }

    // The media card's reserved window height is held through the collapse
    // morph, then handed back so the surface shrinks while nothing animates
    Timer {
        id: mediaCollapse

        interval: Config.animationDuration + 20
        repeat: false

        onTriggered: {
            if (!IslandService.mediaExpanded)
                island.mediaRoom = false;
        }
    }

    // Rebuild the target list when a submenu or the tray replaces the buttons
    // under the ring
    Connections {
        target: IslandService

        function onShownChanged() {
            // The open/close transition is opacity-only; width animation is
            // enabled only after the pill has settled open so cycling and
            // submenu changes slide instead of snapping
            if (IslandService.shown) {
                pillClose.stop();
                island.pillOpen = true;
            } else {
                pillClose.restart();

                // The island is closed: drop the remembered focus so the
                // next open starts from the first button again
                island.focusMemory = {};
            }
        }

        function onMediaExpandedChanged() {
            if (IslandService.mediaExpanded) {
                mediaCollapse.stop();
                island.mediaRoom = true;
            } else {
                mediaCollapse.restart();
            }

            // The active target list swaps between the conveyor and the
            // card's transport controls, so restart the keyboard walk — and
            // again once the swap has faded through, since the incoming
            // surface is not collectable while it is still at opacity 0
            // (see selectionSettle)
            selectionSettle.restart();

            Qt.callLater(function() {
                if (island.keyboardActive)
                    island.refreshSelection(true);
            });
        }

        function onLauncherOpenChanged() {
            // Focus has to be handed back. The launcher's text field takes Qt
            // focus from keyHandler when it opens, and nothing gives it back
            // on the way out: keyboardActive stays true across the whole
            // transition (it counts the field too), so onKeyboardActiveChanged
            // never fires and never re-focuses keyHandler. Without this the
            // island keeps the compositor's keyboard focus but has no focus
            // item inside it, and the ring stays dead until something else
            // nudges it.
            if (!IslandService.launcherOpen)
                Qt.callLater(function() { keyHandler.forceActiveFocus(); });

            // The target list swaps between the launcher (which has no ring)
            // and whichever view is underneath, so restart the walk — and
            // again once the swap has faded through, since the incoming slot
            // is not collectable while it is still at opacity 0
            selectionSettle.restart();

            Qt.callLater(function() {
                if (island.keyboardActive)
                    island.refreshSelection(true);
            });
        }

        // Opening or closing an icon's menu swaps the whole target list (the
        // icon row for the menu's rows, or back), and walking into a submenu
        // replaces those rows with another set. Both are a reset: the ring has
        // to start at the new list's first row rather than hold an index into
        // the list that just went away.
        function onMenuTargetChanged() {
            selectionSettle.restart();

            Qt.callLater(function() {
                if (island.keyboardActive)
                    island.refreshSelection(true);
            });
        }

        function onMenuPathChanged() {
            selectionSettle.restart();

            Qt.callLater(function() {
                if (island.keyboardActive)
                    island.refreshSelection(true);
            });
        }

        function onTrayOpenChanged() {
            // The tray swap replaces the pin row with the tray row, but the
            // toggle button itself is the same widget, so the ring holds on it
            // across the swap instead of restoring a remembered index that
            // now points into whichever list took over
            selectionSettle.restart();

            Qt.callLater(function() {
                if (island.keyboardActive) {
                    island.refreshSelection(true);

                    // The tray toggle is the last target of the applications
                    // row and survives the swap, so keep the focus on it
                    if (island.keyboardItems.length > 0) {
                        island.selectedIndex = island.keyboardItems.length - 1;
                        island.layoutTick++;
                        island.rememberFocus();
                    }
                }
            });
        }
    }

    // A menu's rows are rebuilt whenever its source changes, and the sources
    // change *while the menu is open*: a tray application republishes its
    // layout (an entry enabling, a "Pause" becoming "Resume"), and an
    // application menu's window rows follow WindowsService, which re-reads on
    // every compositor window event — a title change is enough.
    //
    // Each rebuild destroys the row delegates and creates new ones, so the
    // ring's remembered targets are stale the moment it happens. Measured: one
    // Down keypress after a rebuild selected a destroyed MouseArea and the
    // ring drew a zero-size box with a NaN radius.
    //
    // `false` keeps the index, so a rebuild that does not change the row count
    // leaves the ring where the user put it.
    Connections {
        target: menuView

        function onRowsChanged() {
            if (island.keyboardActive)
                island.refreshSelection(false);
        }
    }

    // The control centre's ring changes the same way, and needs the same
    // treatment: expanding a device list adds its rows to the middle of the
    // ring, collapsing one takes them away, and a device appearing or going
    // away rebuilds the Repeater and destroys the row items the ring is
    // holding (see ControlView.ringContents).
    //
    // Both passes, unlike the menu's: a collapsing list animates out over
    // durationStandard and its rows are still `visible` for that long, so the
    // immediate refresh can still collect rows that are on their way out and
    // selectionSettle is what finally drops them. `false` keeps the index, so
    // a hotplug that does not change the row count leaves the ring where the
    // user put it.
    // Paging the clock panel swaps which view's controls are in the scene, so
    // the ring has to be re-walked — and `false` keeps the index, which with the
    // per-view focus memory (see keyboardContext) is what returns the ring to
    // the control it was on rather than to the panel's first one.
    //
    // Both passes, like the control centre's: the pages are all shown while the
    // strip is sliding, so the immediate walk can still collect the outgoing
    // view's controls and selectionSettle is what finally drops them.
    Connections {
        target: clockView

        function onRingContentsChanged() {
            if (island.keyboardActive)
                island.refreshSelection(false);

            selectionSettle.restart();
        }
    }

    Connections {
        target: controlView

        function onRingContentsChanged() {
            if (island.keyboardActive)
                island.refreshSelection(false);

            selectionSettle.restart();
        }

        // The panel changed level: a group of actions took the surface, or gave
        // it back. That is a different *list*, not a changed one, so the ring
        // starts at the new level's first target rather than holding an index
        // into the one that just slid away — and `refreshSelection(true)`
        // resumes this level's remembered focus if it has been here before
        // (keyboardContext keys the group).
        function onDetailOpenChanged() {
            if (island.keyboardActive)
                island.refreshSelection(true);

            selectionSettle.restart();
        }

        // The strip slides over durationStandard, so the ring has to re-map to
        // its control every frame of it: mapToItem() is not reactive, and
        // without this the ring would sit where the control was until something
        // else bumped the tick. Same mechanism as the pill's own width and
        // height changes above.
        //
        // There is no `onTogglePageChanged` beside it any more, and nothing is
        // missing. `retargetSelection` existed because the old grid kept every
        // tile in the ring whatever page it was on, so a page turned by wheel or
        // IPC could leave the selection on a tile that had slid out of sight
        // while Enter still activated it. Only the page on screen is `visible`
        // now, so a page turn changes `ringContents` and the handler above
        // re-walks — the same way the clock panel's does.
        function onPageOffsetChanged() {
            if (island.keyboardActive)
                island.layoutTick++;
        }
    }

    // The notification centre's ring changes the same way a menu's rows do,
    // and more often: its cards are a Repeater over a JS array rebuilt on
    // every change to the tracked set, so an arrival or a dismissal destroys
    // every item the ring is holding, and expanding a group swaps its collapsed
    // card for its whole list. `false` keeps the index, so a notification
    // arriving in another group leaves the ring where the user put it.
    //
    // Both passes, but not for the control centre's reason: a group's two faces
    // gate the ring on *state* rather than on their cross-fade (see
    // NotificationGroup), so the immediate walk is already looking at the right
    // face. What the second pass is for here is the *reveal* — a group opening
    // grows the list under the ring over animationDuration, so the scroll
    // position the immediate pass worked out is stale by the time the morph
    // settles, and the walk is re-run against the geometry it ended at.
    Connections {
        target: notificationView.panel

        function onRingContentsChanged() {
            if (island.keyboardActive)
                island.refreshSelection(false);

            selectionSettle.restart();
        }

        // The list scrolled under the ring. The keyboard's own moves already
        // re-map through selectTarget; this is the wheel, which reaches the
        // panel's Flickable directly (see the pill's onWheel).
        function onScrollYChanged() {
            if (island.keyboardActive)
                island.layoutTick++;
        }
    }

    // The cursor holds the island open indefinitely. The hidden hover strip
    // and the pill itself both report hover; either one is enough, so moving
    // from the strip onto the open pill never starts the idle countdown
    function updateHover() {
        IslandService.hovered = pillHover.hovered || catcherHover.hovered;
    }

    // The keyboard walk follows whichever surface owns the pill. A
    // notification surface replaces the media card too, so the pill can
    // morph back to its compact shape when the notifications go away.
    onNotificationOpenChanged: {
        if (notificationOpen && IslandService.mediaExpanded)
            IslandService.collapseMedia();

        if (keyboardActive) {
            refreshSelection(true);
            // ...and again once the surface swap has finished, see below
            selectionSettle.restart();
        }
    }

    // Rebuilds the keyboard ring once a view or surface swap has actually
    // finished fading.
    //
    // `collectKeyboardItems` skips items that are not `visible`, and both the
    // conveyor's slots and the pill's surfaces are gated on
    // `visible: opacity > 0.001`. An incoming view is therefore *not*
    // collectable on the frame the swap is announced — it is still at opacity
    // 0 — so a refresh fired right then walks the scene and finds no targets,
    // leaving `selectedIndex` at -1 and no ring. It stayed that way until some
    // later input happened to rebuild it, which is why keyboard navigation
    // appeared to die when leaving the notification panel or the status view:
    // any swap into a view whose targets were still invisible lost the ring.
    //
    // Every handler that changes the target set fires the immediate refresh
    // *and* restarts this. The immediate pass wins when the targets are
    // already up; this is the backstop when they are mid-fade.
    Timer {
        id: selectionSettle

        interval: Config.durationStandard + 20
        repeat: false
        onTriggered: if (island.keyboardActive) island.refreshSelection(true)
    }

    Rectangle {
        id: hoverCatcher

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        // Closed, this is a thin strip spanning the width the island would
        // occupy, so the cursor finds it anywhere along the top edge. Once the
        // notch is showing it grows to cover the notch too, so the thing the
        // user is aiming at is a comfortable click target rather than 4px.
        //
        // It stays no larger than it needs to be: this geometry *is* the
        // window's input region, so every pixel of it is a pixel that stops
        // clicks reaching the window underneath.
        width: island.pillOpen ? pill.width : island.closedWidth
        // Measures from panelReservedHeight, not reservedPillHeight: the
        // latter only covers the conveyor and the media card, so with the
        // notification centre up the region was 428x44 against a 428x420
        // panel. Everything below 44px — most of the centre —
        // fell outside the window entirely, so those clicks reached the dim
        // backdrop underneath and dismissed the island instead of pressing
        // the thing under the cursor.
        //
        // This was latent for as long as the notification surface has existed;
        // it only became destructive once the backdrop started closing the
        // island on click, because before that the fall-through did nothing.
        height: island.pillOpen
            ? Config.outerGap + island.panelReservedHeight
            : island.notchVisible
                ? Config.notchHeight + island.hoverStripHeight
                : island.hoverStripHeight
        color: "transparent"

        // Hovering the catcher (the strip while hidden, the whole island
        // while open) opens it and keeps it open
        HoverHandler {
            id: catcherHover
            // Once the pill is open this catcher overlaps the visible pill.
            // Keep its geometry for the layer-shell input mask, but do not
            // let its pointer handler compete with controls inside the pill.
            enabled: !island.pillOpen
            onHoveredChanged: island.updateHover()
        }

        // The island's own gestures: scroll to cycle, and a click on empty
        // space.
        //
        // A MouseArea, below the pill, with no `enabled` guard. Both matter:
        //
        //  - These used to be a TapHandler plus a wheel MouseArea, each
        //    guarded `enabled: !island.pillOpen` — and `pillOpen` is true for
        //    the island's entire visible life, so all of it was dead code
        //    whenever it could have mattered. Scroll-to-cycle (the only
        //    onWheel handler in the shell, and the documented way to change
        //    views and back out of submenus), folding the media card by
        //    clicking empty space, and dismissing a pinned island by clicking
        //    empty space were all unreachable (DI-018). The guard had been
        //    added to stop this catcher competing for hover with the pill's
        //    controls — a problem a HoverHandler never had, and which was not
        //    the real cause of the hover bug anyway (that was DI-008).
        //
        //  - A MouseArea rather than a TapHandler, because a MouseArea only
        //    receives a press no item above it accepted. That is exactly the
        //    "empty space" semantics wanted here: a click on any control
        //    inside the pill is claimed by that control and never reaches
        //    this. A TapHandler takes a passive grab and would fire *as well*
        //    as the control, so clicking a button in keyboard mode would also
        //    dismiss the island.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton

            onClicked: {
                // Closed: the notch is the affordance, so a click here is the
                // gesture that opens the island — committed and dimmed, and
                // the same click is what makes the compositor hand over
                // keyboard focus, so both input methods work immediately.
                if (!IslandService.shown) {
                    IslandService.openFromPointer();
                    return;
                }

                // Open: the island's own empty space navigates nowhere. It
                // keeps the island alive and nothing else.
                //
                // Back and close are the dim backdrop's two gestures and only
                // its own (see IslandDim) — outside the pill, where there is
                // nothing to hit by accident. Inside the pill they were a
                // hazard: the padding ring and the space beside a short row
                // are a few pixels from the row you were aiming at, and the
                // launcher's background is part of the thing you are typing
                // into, so a near-miss threw away a query or a surface you
                // were still reading. The target for "I am done with this" is
                // the whole screen behind the island instead.
                //
                // An uncommitted island still commits here through
                // interact(), which is what puts that backdrop on screen in
                // the first place.
                IslandService.interact();

                // A click is a focus grant under OnDemand, so if the keyboard
                // is still not ours the retry loop had already stood down (see
                // focusRegain) and was wrong to. Start it over: the user has
                // just told us, with a pointer, that they are using this
                // island — which is the whole condition the loop gave up on.
                if (!island.keyboardActive)
                    island.beginFocusRegain();
            }

            // On a base view this cycles (down forward, up back); inside a
            // submenu or subview any direction backs out one level. Debounced
            // in IslandService so one gesture is one action.
            //
            // A touchpad reports high-resolution scrolling through
            // `pixelDelta` and may leave `angleDelta` at zero, so read
            // pixelDelta first and fall back to angleDelta — reading only
            // angleDelta is how a touchpad ends up feeling unresponsive or
            // inconsistent against a wheel. Horizontal is folded in so a
            // sideways swipe still cycles rather than doing nothing.
            //
            // The compositor has already applied the device's own
            // natural-scroll setting by this point, so the delta sign already
            // matches the scroll direction (negative is down) and no
            // correction is needed; `island.scrollInvert` is an escape hatch
            // for the island, flippable at runtime over IPC.
            onWheel: wheel => {
                // A notification surface scrolls its own list. This handler
                // sits below the pill, so it only ever sees a wheel event the
                // panel's Flickable did not take — which happens whenever the
                // list is short enough to fit. Cycling then read as the panel
                // closing itself under the cursor (DI-036), so scrolling over
                // a notification surface does nothing here by design.
                if (island.notificationOpen)
                    return;

                // The launcher scrolls its own result list and consumes the
                // wheel to do it, so this normally sees nothing while it is
                // open. Guarded anyway: a wheel event that slipped past would
                // cycle the view out from under a half-typed query.
                if (IslandService.launcherOpen)
                    return;

                const dy = wheel.pixelDelta.y !== 0
                    ? wheel.pixelDelta.y : wheel.angleDelta.y;
                const dx = wheel.pixelDelta.x !== 0
                    ? wheel.pixelDelta.x : wheel.angleDelta.x;
                const delta = dy !== 0 ? dy : dx;
                if (delta === 0)
                    return;

                // Touchpads scroll at high resolution: they populate
                // pixelDelta and report angles that are not whole wheel
                // notches (a notch is 120). A wheel gives multiples of 120
                // with no pixelDelta. That is the only way to tell the two
                // apart here — QML's WheelEvent does not expose the device —
                // and it only selects which per-device invert preference
                // applies. The signs themselves are not opposite for the same
                // scroll direction, because the compositor already applies
                // each device's natural-scroll setting. See
                // Config.scrollInvertCycle*.
                const highRes = wheel.pixelDelta.y !== 0 || wheel.pixelDelta.x !== 0
                    || wheel.angleDelta.y % 120 !== 0 || wheel.angleDelta.x % 120 !== 0;

                const invert = highRes
                    ? island.scrollInvertTouchpad : island.scrollInvert;
                const direction = (delta < 0 ? 1 : -1) * (invert ? -1 : 1);

                island.lastWheel = {
                    pixel: [wheel.pixelDelta.x, wheel.pixelDelta.y],
                    angle: [wheel.angleDelta.x, wheel.angleDelta.y],
                    qtInverted: wheel.inverted,
                    device: highRes ? "touchpad" : "wheel",
                    used: delta,
                    inverting: invert,
                    direction: direction
                };

                IslandService.interact();
                IslandService.cycleScroll(direction);
            }
        }
    }

    // Slots a view into the pill: the active view sits centered while the
    // inactive ones park just outside the pill's clip, above or below by
    // their conveyor distance. Switching views then plays as a vertical
    // conveyor: the outgoing view leaves through one edge while the
    // incoming one arrives through the other, in the cycle's direction
    component ViewSlot: Item {
        id: slot

        // Which service view this slot holds, e.g. "workspaces"
        required property string viewName

        readonly property bool active: IslandService.view === viewName

        // ---- the two axes, made explicit -------------------------------
        //
        // A slot is either a member of the scroll cycle or an overlay. Cycle
        // members ride the conveyor; overlays (status, speech, the recording
        // submenus) replace the conveyor outright and cross-fade in place.
        //
        // These used to be tangled together inside `distance`, which returned
        // a *position* of 2 to mean "not shown" — so an overlay swap snapped
        // the outgoing view 128px down (instantly out of the panel) while its
        // opacity eased out over 250ms. Position and opacity disagreed, which
        // is what made the swap pop instead of animating like every other
        // transition, and it is also what DI-001 exposed once the panel
        // stopped clipping. Separating "where is it" from "is it shown" fixes
        // both.
        readonly property bool cycleMember: IslandService.views.includes(viewName)

        // An overlay owns the panel. A transient peek outranks every parked
        // view in IslandService.view, so it has to outrank them here too:
        // otherwise the visible slot and the focus/click targets disagree
        // while a notification or workspace switch peeks over the status,
        // speech or recording view.
        //
        // The launcher is the exception that outranks the peek, matching the
        // view chain in IslandService: a peek must not show through a surface
        // the user is typing into. (IslandService.peek() drops peeks taken
        // while it is open, so this is belt and braces for one already in
        // flight.)
        // An icon's menu joins the launcher above the peek, matching the view
        // chain in IslandService: it is a surface the user is clicking through
        // and a peek must not take it away mid-gesture.
        // The control centre joins them above the peek on the same reasoning:
        // its sliders are dragged and its rows clicked, so a peek must not
        // take it away mid-gesture.
        // The clock panel is in here for the reason the others are, and leaving
        // it out is exactly what it looks like: the default view kept drawing
        // *through* the panel and kept taking clicks, because a slot that is
        // not told an overlay owns the pill still believes it is shown. The
        // one-visible-surface invariant is asserted on `visible` and nothing
        // else (R-A1), so a surface that forgets to claim the pill is a surface
        // that shares it.
        // The assistant is the same kind of claim and the same kind of bug if
        // omitted — it is a small view rather than a panel, which changes
        // nothing about who owns the pill while it is up.
        readonly property bool overlayActive: IslandService.launcherOpen
            || IslandService.menuOpen
            || IslandService.controlOpen
            || IslandService.clockOpen
            || IslandService.agentOpen
            || (IslandService.peeked === ""
                && (IslandService.statusOpen || IslandService.heldOpen))

        // Signed conveyor distance, in cycle steps, for slots that are
        // actually riding the conveyor: 0 for the active view, up to
        // ±length/2 at the wrap seam. The seam maps into the positive half,
        // so the one slot that wraps from one end of the line to the other
        // teleports at exactly |distance| = length/2 — always outside the
        // visible range, whatever the view count.
        //
        // Overlays, and cycle members while an overlay is up, stay at 0: they
        // do not move, they fade.
        readonly property real distance: {
            if (!slot.cycleMember || slot.overlayActive)
                return 0;

            const names = IslandService.views;
            const n = names.length;
            let d = (names.indexOf(viewName) - island.conveyor) % n;
            d = ((d % n) + n) % n;
            if (d > n / 2)
                d -= n;
            return d;
        }

        // Whether this slot should be on screen. The active slot always is;
        // a cycle member mid-slide also is, because its neighbour is coming
        // in past it and both are visible for the length of the slide.
        //
        // That neighbour only earns `shown` while the conveyor is actually
        // moving (conveyor !== conveyorTarget), not merely whenever it is
        // parked one step away — which, at rest, is exactly where it always
        // sits. Without this, closing an overlay (the launcher, say) flips
        // overlayActive false on every slot in the same frame, so the
        // neighbour's "<= 1" distance comes true immediately and it fades
        // in right alongside the view actually being returned to — and the
        // pill's clip, mid-shrink back to the compact height, hasn't caught
        // up yet to hide it. Gating on the conveyor's own motion keeps the
        // neighbour parked (and clipped) for an overlay close, which never
        // moves it, while leaving a real cycle slide untouched.
        readonly property bool shown: slot.active
            || (slot.cycleMember && !slot.overlayActive
                && Math.abs(slot.distance) <= 1
                && island.conveyor !== island.conveyorTarget)

        // The panel sizes itself from the ACTIVE slot, resolved the instant
        // the view changes rather than derived from the animated conveyor.
        //
        // This replaced `Math.abs(distance) < 1 ? implicitWidth : 0` summed
        // with Math.max over every slot. That was a step function of an
        // animated value: the outgoing view contributed its full width until
        // the 250ms slide *finished*, so the panel's width target only became
        // correct at the end and `Behavior on width` then ran a second, fresh
        // 250ms animation — contraction took twice as long as expansion and
        // stood still for the first half of it (DI-004). Mid-slide content is
        // now contained by the panel's clip instead, which is what clipping
        // is for.
        readonly property real targetWidth: slot.active ? implicitWidth : 0

        // Content metrics this slot contributes to the panel when it is
        // active. Defaults suit the compact views; a view that needs its own
        // height or padding declares it at the instantiation site, so the
        // panel never has to reach into one particular view (DI-017).
        property real contentHeight: island.compactPillHeight
        property real horizontalPadding: island.padding
        property real verticalPadding: 0

        readonly property real targetHeight: slot.active
            ? contentHeight + 2 * verticalPadding : 0
        readonly property real targetHorizontalPadding: slot.active
            ? horizontalPadding : 0

        anchors.fill: parent
        // Parked slots never take input, even mid-flight through the pill.
        // `enabled` states the intent; `visible` below is what actually
        // enforces it — see DI-008.
        enabled: active

        // During a normal cycle this never toggles: the outgoing and incoming
        // slots both satisfy `shown` for the whole slide (including the one
        // slot teleporting across the wrap seam, which jumps between two
        // positions that are both out of range), so the Behaviors below have
        // nothing to animate and the Translate alone carries the motion.
        //
        // They do the work for overlay swaps, which now stay at distance 0
        // and cross-fade — the same motion the media and notification
        // surfaces use, so every surface change in the island animates the
        // same way.
        opacity: slot.shown ? 1 : 0
        scale: slot.shown ? 1 : 0.96

        // A faded-out slot leaves the scene, for the same reason the pill's
        // surfaces do (DI-008): an overlay-hidden slot sits at distance 0,
        // inside the panel's clip, so unlike the old parked-at-128px slots it
        // would otherwise still be in the input path.
        visible: opacity > 0.001

        Behavior on opacity {
            NumberAnimation { duration: Config.animationDuration; easing.type: Config.easingStandard }
        }

        Behavior on scale {
            NumberAnimation { duration: Config.animationDuration; easing.type: Config.easingStandard }
        }

        transform: Translate {
            // A full pill's travel clears the clip in either direction;
            // animation is driven by the conveyor's Behavior, not here
            y: slot.distance * (island.pillHeight + island.padding)
        }
    }

    Item {
        id: pill

        anchors.horizontalCenter: parent.horizontalCenter
        // The notch *is* this pill, at its smallest: closed, it sits flush
        // with the screen edge showing only Config.notchHeight of itself, and
        // opening drops it down to its gap and grows it to the view's height.
        // So clicking the notch animates the island into place rather than
        // cross-fading between two separate objects.
        //
        // Fully hidden it parks just above the edge, out of sight.
        y: IslandService.shown
            ? Config.outerGap
            : island.notchVisible ? 0 : -Config.notchHeight
        // The pill grows into the media card when the indicator is clicked.
        // The notification centre takes precedence: the same pill morphs into
        // it instead of sitting above it. Every open size change rides the
        // Behaviors below; the hidden notch stays a snap so the open/close
        // fade never morphs
        height: !IslandService.shown
            ? Config.notchHeight
            : island.notificationOpen
                ? Config.notificationPanelHeight
                : IslandService.mediaExpanded
                    ? mediaView.implicitHeight : island.pillHeight
        // Pill width is the ACTIVE view's own width, resolved the moment the
        // view changes — not derived from the animated conveyor. The
        // notification centre takes the whole reading width; the expanded
        // card takes the whole card width.
        //
        // Mid-slide, the outgoing view keeps its own width and is clipped by
        // the shrinking panel rather than holding the panel open. That makes
        // growing and shrinking the same operation in opposite directions
        // (DI-004); previously shrinking waited for the slide to finish
        // before it even started.
        width: !IslandService.shown
            ? island.closedWidth
            : island.notificationOpen
                ? Config.notificationPanelWidth
                : IslandService.mediaExpanded
                    ? mediaView.implicitWidth
                    : island.activeSlotWidth + island.pillHorizontalPadding * 2
        // Always exactly half the height in the compact and media states.
        readonly property real capsuleRadius: height / 2

        // A panel surface (the notification centre, the launcher) is not a
        // capsule, but its radius still tracks the pill's own live (animated)
        // size rather than snapping straight to the panel's fixed corner
        // radius: while the pill is still short the capsule radius wins out,
        // and once it grows past twice the panel radius the corner settles
        // there.
        readonly property real panelRadius:
            Math.min(island.panelCorner, height / 2, width / 2)

        // 1 while the pill wears the panel's corner, 0 while it wears its
        // own. Driven imperatively rather than bound to panelShape
        // because the two directions are deliberately *not* symmetric:
        //
        //  - Opening snaps it over. The pill is compact-height when the morph
        //    starts, where the capsule radius (18) and the panel radius (20)
        //    are the same corner to the eye, so there is nothing to animate —
        //    and anything slower would let the panel grow tall while the
        //    corner was still half-capsule, which is an oval.
        //  - Closing holds it, so the panel shrinks at the corner it already
        //    had, and only hands that corner back over the tail of the morph
        //    (Config.durationCornerHold / durationCornerRelease). Flipping it
        //    with the state instead took the radius from 20 straight to half
        //    the panel height, so the centre visibly became a circle and then
        //    an island rather than just getting smaller.
        property real cornerMorph: 0

        // Exact at both ends: the endpoints are the two formulas above, so
        // every settled state has precisely the radius it always had.
        readonly property real radius: pill.cornerMorph * pill.panelRadius
            + (1 - pill.cornerMorph) * pill.capsuleRadius

        Connections {
            target: island

            function onPanelShapeChanged() {
                cornerHold.stop();
                cornerRelease.stop();

                if (island.panelShape)
                    pill.cornerMorph = 1;
                else
                    cornerHold.restart();
            }
        }

        Timer {
            id: cornerHold

            interval: Config.durationCornerHold
            repeat: false

            // Guarded: a panel surface can be reopened inside the hold, in
            // which case the corner it is holding is the one it should keep
            onTriggered: if (!island.panelShape) cornerRelease.restart()
        }

        NumberAnimation {
            id: cornerRelease

            target: pill
            property: "cornerMorph"
            to: 0
            duration: Config.durationCornerRelease
            easing.type: Config.easingStandard
        }

        // What the three background pieces below are filled with.
        //
        // **The notch wears the frame's colour, and the island wears its own.**
        // The notch is the closed pill sitting flush against the top edge, on
        // top of the frame FrameModule draws around the screen — so painting it
        // in the island's background made it a visibly different object stuck
        // to the frame, a tab rather than a part of the edge. In the frame's
        // colour it reads as the edge thickening where you can click it, which
        // is what it is.
        //
        // Animated, on the same duration as the open morph, so the colour
        // changes *as* the shape does: the thing you clicked grows out of the
        // frame and becomes the island on the way down. One motion, not a
        // shape change with a palette swap stapled to it.
        //
        // The border is already handled separately — it is off while the notch
        // is up and traces the pill once it opens, for the same reason.
        // Not `readonly`: the Behavior below writes it, and a Behavior on a
        // readonly property is rejected at load.
        property color surfaceColor: island.notchVisible
            ? Config.frameColor : Config.backgroundColor

        Behavior on surfaceColor {
            ColorAnimation {
                duration: Config.animationDuration
                easing.type: Config.easingStandard
            }
        }

        // The background is three pieces, not one uniformly-rounded
        // rectangle: a capped top (rounded top corners, flat bottom), a
        // capped bottom (rounded bottom corners, flat top) that slides down
        // as the pill grows, and a sharp-edged fill stretching between them.
        // A single Rectangle that merely clamps its own radius still reads
        // as one blob stretching into an oval while width and height animate
        // together; this decomposition keeps the top corners planted in
        // place and only ever moves the bottom corners down — and the sides
        // in or out to match the target width — so growth reads as the
        // shape getting taller with its rounded ends staying rounded,
        // never as it passing through a circle or oval.
        //
        // Each cap is a clipped window onto a full, properly-proportioned
        // pill twice its own height (radius exactly half that height, so
        // Qt's own "radius can't exceed half the smaller dimension" clamp
        // never kicks in) showing only its rounded half. A per-corner radius
        // sized to the cap's own short height would ask for a corner twice
        // as large as that clamp allows and get silently halved instead.
        Item {
            id: topCap
            width: pill.width
            height: pill.radius
            clip: true

            Rectangle {
                width: topCap.width
                height: pill.radius * 2
                radius: pill.radius
                color: pill.surfaceColor
            }
        }

        Rectangle {
            id: middleFill
            y: pill.radius
            width: pill.width
            height: Math.max(0, pill.height - pill.radius * 2)
            color: pill.surfaceColor
        }

        Item {
            id: bottomCap
            y: pill.height - pill.radius
            width: pill.width
            height: pill.radius
            clip: true

            Rectangle {
                y: -pill.radius
                width: bottomCap.width
                height: pill.radius * 2
                radius: pill.radius
                color: pill.surfaceColor
            }
        }

        // Traces the pill's real outline. Unlike the fill above there is no
        // internal seam to hide here, so the border stays one rectangle,
        // clamped by the exact same radius as the fill pieces.
        Rectangle {
            id: pillBorder
            anchors.fill: parent
            color: "transparent"
            radius: pill.radius
            // The notch is the closed pill, and its outline reads as a box
            // sitting on the screen edge rather than a shape. Trace the pill
            // only once it is open; the border returns as the notch grows.
            border.width: island.notchVisible ? 0 : 1
            border.color: Qt.rgba(1, 1, 1, 0.08)
        }

        // The panel always clips. Nothing inside it may draw outside it.
        //
        // This used to be conditional: the status view's meters owned in-tree
        // tooltip bubbles positioned below the pill, so `clip` was switched
        // off for the whole time that view was active — and with containment
        // gone, the outgoing view (parked 128px down, fading out over 250ms)
        // was plainly visible under the panel on every entry (DI-001). An
        // earlier attempt tied `clip` to the aggregate hover state instead,
        // which re-clipped the instant hover was lost and swallowed the
        // tooltip. Tooltips now render in OverlayLayer, a sibling above this
        // panel, so there is nothing left that needs to escape and the
        // trade-off is gone. The `z` flip that went with it is gone too.
        clip: true

        // The pill sits above the hidden hover catcher, so it reports its
        // own hover too; together they hold the island open while the
        // cursor is anywhere on the visible island
        HoverHandler {
            id: pillHover
            onHoveredChanged: island.updateHover()
        }

        // Visible as the notch as well as when open, since they are the same
        // object. Only a fully hidden island fades out.
        opacity: (IslandService.shown || island.notchVisible) ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Config.animationDuration; easing.type: Config.easingStandard } }

        // Always animated, including the open and close morphs. These used to
        // be gated behind a flag so showing and hiding stayed "a pure fade"
        // with the geometry snapping while invisible — which made
        // sense when the closed pill was a 12px circle parked off-screen and
        // nobody was meant to see it move. Now the closed state is the notch,
        // which the user looks at and clicks, so the open *is* the morph: the
        // notch drops and grows into the island, and closing reverses it.
        Behavior on width {
            NumberAnimation { duration: Config.animationDuration; easing.type: Config.easingStandard }
        }

        Behavior on height {
            NumberAnimation { duration: Config.animationDuration; easing.type: Config.easingStandard }
        }

        Behavior on y {
            NumberAnimation { duration: Config.animationDuration; easing.type: Config.easingStandard }
        }

        // Keep the keyboard selection ring mapped to its target while the
        // pill changes size (view changes and the media morph animate both)
        onWidthChanged: island.layoutTick++
        onHeightChanged: island.layoutTick++

        // Compact views ride the conveyor inside this layer. Expanding the
        // media card fades and scales the whole conveyor down so the pill
        // appears to morph into the card rather than swap its contents.
        //
        // Pinned to the compact pill height rather than filling the pill
        // (anchors.fill would track pill.height, which keeps growing well
        // past this layer's own content while media/notification surfaces
        // are open). Centering content inside a height that's still rising
        // toward a 420px panel would drag the indicators visibly down the
        // island before the fade finishes; keeping this layer's own height
        // fixed at the compact size means its content never has anywhere
        // to drift to, and it just fades/scales out in place.
        Item {
            id: slotLayer

            anchors.top: parent.top
            width: parent.width
            height: island.pillHeight
            // This surface owns the pill whenever no overlay surface does.
            // Requires the island to be open: while the pill is showing as the
            // notch there is only Config.notchHeight of it, and the clip would
            // otherwise show a sliver of the indicators through the tab.
            readonly property bool active: IslandService.shown
                && !IslandService.mediaExpanded && !island.notificationOpen

            enabled: !IslandService.mediaExpanded
            opacity: slotLayer.active ? 1 : 0
            scale: slotLayer.active ? 1 : 0.92

            // A fully faded-out surface leaves the scene entirely.
            //
            // `enabled: false` alone is not enough: Qt's effective-enable
            // propagation early-returns on a subtree that already matches the
            // new state, so descendants with their own `enabled` bindings can
            // stay effectively enabled under a disabled ancestor and keep
            // owning pointer input. That is DI-008 — the hidden media card's
            // transport buttons were stealing hover and clicks across the
            // right half of the pill in every view. Only `visible: false`
            // reliably removes a subtree from input delivery.
            //
            // `active` covers the whole time this surface should be on screen
            // (so it is never missing for a frame at the start of a fade-in),
            // and the opacity term keeps it in the scene for the rest of a
            // fade-out, dropping it only once it is actually invisible.
            visible: slotLayer.active || slotLayer.opacity > 0.001

            Behavior on opacity {
                NumberAnimation { duration: Config.animationDuration; easing.type: Config.easingStandard }
            }

            Behavior on scale {
                NumberAnimation { duration: Config.animationDuration; easing.type: Config.easingStandard }
            }

            ViewSlot {
                id: defaultSlot
                viewName: "default"
                implicitWidth: defaultView.implicitWidth

                DefaultView {
                    id: defaultView
                    anchors.centerIn: parent
                }
            }

            // Stands in for the slot above while a capture is running: the two
            // share cell 0 of the cycle and never both hold it
            // (IslandService.views). A cycle member like the default row and
            // not an overlay — so the conveyor carries it, scrolling away from
            // it slides exactly as it always did, and the swap between the two
            // is the one transition that cross-fades in place, because neither
            // of them moves when the cell changes hands.
            ViewSlot {
                id: recordingSlot
                viewName: "recording"
                implicitWidth: recordingView.implicitWidth

                RecordingView {
                    id: recordingView
                    anchors.centerIn: parent
                }
            }

            // The one view with metrics of its own: its meters are taller
            // than a compact row and it wants tighter horizontal padding.
            // Declared here rather than special-cased in the panel (DI-017).
            ViewSlot {
                id: statusSlot
                viewName: "status"
                implicitWidth: statusView.implicitWidth
                contentHeight: statusView.implicitHeight
                horizontalPadding: statusView.horizontalPadding
                verticalPadding: statusView.verticalPadding

                StatusView {
                    id: statusView
                    anchors.centerIn: parent
                }
            }

            ViewSlot {
                id: workspacesSlot
                viewName: "workspaces"
                implicitWidth: workspacesView.implicitWidth

                WorkspacesView {
                    id: workspacesView
                    anchors.centerIn: parent
                }
            }

            ViewSlot {
                id: applicationsSlot
                viewName: "applications"
                implicitWidth: applicationsView.implicitWidth

                ApplicationsView {
                    id: applicationsView
                    anchors.centerIn: parent
                }
            }

            // Speech-to-text view: shown while IslandService holds the island
            // open for a session
            ViewSlot {
                id: speechSlot
                viewName: "speech"
                implicitWidth: speechView.implicitWidth

                SpeechView {
                    id: speechView
                    anchors.centerIn: parent
                }
            }

            // The omni launcher. An overlay, out of the scroll cycle: it is
            // entered deliberately and is modal over the views while it is up.
            //
            // It declares all three metrics, so the pill takes its size and
            // padding from the launcher itself and the panel needs no special
            // case for it (DI-017). The launcher's own content height changes
            // as the result list grows and shrinks, which is what makes the
            // island morph while you type — inside height the window already
            // reserved, see maxPillHeight.
            ViewSlot {
                id: launcherSlot
                viewName: "launcher"
                implicitWidth: launcherView.implicitWidth
                contentHeight: launcherView.implicitHeight
                horizontalPadding: launcherView.horizontalPadding
                verticalPadding: launcherView.verticalPadding

                LauncherView {
                    id: launcherView
                    anchors.centerIn: parent
                }
            }

            // The menu behind an icon in the applications view — a tray item's
            // own DBusMenu, or a pinned application's desktop actions. An
            // overlay like the launcher, out of the scroll cycle: entered by
            // right-clicking an icon, left through the island's back gesture.
            //
            // It declares all three metrics, so the pill takes its size and
            // padding from the menu itself and the panel needs no special case
            // for it (DI-017). Its content height changes as entries arrive
            // and as submenus are walked into — inside height the window
            // already reserved, see maxPillHeight.
            ViewSlot {
                id: menuSlot
                viewName: "menu"
                implicitWidth: menuView.implicitWidth
                contentHeight: menuView.implicitHeight
                horizontalPadding: menuView.horizontalPadding
                verticalPadding: menuView.verticalPadding

                MenuView {
                    id: menuView
                    anchors.centerIn: parent
                }
            }

            // The control centre: quick settings — the radios, airplane mode,
            // and the brightness, volume and microphone sliders. An overlay
            // like the launcher and a menu, out of the scroll cycle: entered
            // by clicking the connectivity indicator, left through the
            // island's back gesture.
            //
            // It declares all three metrics, so the pill takes its size and
            // padding from the panel itself and the panel needs no special
            // case for it (DI-017). Its content height changes when a slider's
            // device list expands — inside height the window already reserved,
            // see maxPillHeight.
            ViewSlot {
                id: controlSlot
                viewName: "control"
                implicitWidth: controlView.implicitWidth
                contentHeight: controlView.implicitHeight
                horizontalPadding: controlView.horizontalPadding
                verticalPadding: controlView.verticalPadding

                ControlView {
                    id: controlView
                    anchors.centerIn: parent
                }
            }

            // The clock panel: a calendar, a pomodoro, a timer, world clocks
            // and alarms, one view at a time. An overlay like the launcher and
            // the control centre, out of the scroll cycle: entered by clicking
            // the clock in the default view, left through the island's back
            // gesture.
            //
            // It declares all three metrics, so the pill takes its size and
            // padding from the panel itself and the panel needs no special case
            // (DI-017). Its content height never changes — every view in it is
            // the same height — so the pill morphs on the way in and out and
            // not once in between.
            ViewSlot {
                id: clockSlot
                viewName: "clock"
                implicitWidth: clockView.implicitWidth
                contentHeight: clockView.implicitHeight
                horizontalPadding: clockView.horizontalPadding
                verticalPadding: clockView.verticalPadding

                ClockView {
                    id: clockView
                    anchors.centerIn: parent
                }
            }

            // The assistant. An overlay like the status view rather than a
            // member of the cycle — `IslandService.views` does not list it, so
            // the conveyor leaves it at 0 and it cross-fades in place — and it
            // is reached from the control centre's header, which is the one way
            // in.
            //
            // It publishes no `contentHeight` because it has none to publish:
            // the view is one compact row, so the pill keeps the height it
            // already has and only morphs its width. That changes the day the
            // assistant has a conversation to show, and when it does this slot
            // gains `contentHeight` and the paddings the two panels declare.
            ViewSlot {
                id: agentSlot
                viewName: "agent"
                implicitWidth: agentView.implicitWidth

                AgentView {
                    id: agentView
                    anchors.centerIn: parent
                }
            }
        }

        // Expanded media card. It fills the same pill, so the rounded
        // background, clipping and drop shadow are the island's own shape
        // morphing around it.
        MediaView {
            id: mediaView

            anchors.fill: parent
            readonly property bool active:
                IslandService.mediaExpanded && !island.notificationOpen

            enabled: mediaView.active
            opacity: mediaView.active ? 1 : 0
            scale: mediaView.active ? 1 : 0.96

            // Leaves the scene once faded out — see slotLayer.visible above.
            // This is the surface DI-008 was actually about: its transport row
            // is anchored to the pill's right edge, so while it lingered in
            // the scene it intercepted input over whichever controls happened
            // to sit on the right of the active view.
            visible: mediaView.active || mediaView.opacity > 0.001

            Behavior on opacity {
                NumberAnimation { duration: Config.animationDuration; easing.type: Config.easingStandard }
            }

            Behavior on scale {
                NumberAnimation { duration: Config.animationDuration; easing.type: Config.easingStandard }
            }
        }

        // The notification centre. The pill itself morphs into this surface:
        // same background, border, shadow and rounded outline, with the
        // current island content fading out behind it. Toasts are not here —
        // they float below the island (see toastStack at the bottom of this
        // file).
        NotificationView {
            id: notificationView

            anchors.fill: parent
            enabled: island.notificationOpen

            // Leaves the scene once faded out — see slotLayer.visible above.
            // The panel owns its own opacity, so there is no single opacity to
            // watch here. reservedHeight is the equivalent signal: it is set
            // the moment the centre is wanted and held for the length of the
            // close morph, so it covers the whole fade in both directions.
            visible: island.notificationOpen
                || island.notificationSurfaceHeight > 0
        }

        // Keyboard selection ring: a border around the target Left/Right
        // cycles through. Lives inside the pill so it is clipped with the
        // view and rides the same conveyor
        Rectangle {
            id: selectionRing

            readonly property var target: island.selectedItem

            // mapToItem() is not reactive, so layoutTick forces this to
            // re-map when the target or the pill geometry changes
            readonly property point targetPos: {
                const tick = island.layoutTick;
                return target ? target.mapToItem(pill, 0, 0) : Qt.point(0, 0);
            }

            // `target.width > 0` is not redundant with the null check: a
            // delegate that was destroyed under the ring (a menu whose rows
            // rebuilt, see the Connections on menuView) leaves a reference
            // that is not null and has no geometry, and the ring then drew a
            // zero-size box with a NaN radius until something refreshed it
            visible: island.keyboardActive && target !== null
                && target.width > 0 && !island.selectionOccluded
            x: targetPos.x - 3
            y: targetPos.y - 3
            width: target ? target.width + 6 : 0
            height: target ? target.height + 6 : 0
            // Round the outline to the target's shape: half the smaller
            // dimension of the ring rect means a circle for square buttons
            // and a pill for wider (e.g. clock) ones, so the outline matches
            // the rounded buttons instead of staying a fixed-radius rect.
            // Raw app-icon slots (pinned apps, tray icons) keep a square
            // outline instead of getting rounded
            readonly property real ringRadius: {
                if (target === null)
                    return 8;

                // A target can declare the corner its own background wears,
                // and then the ring traces that instead of being guessed from
                // the target's proportions. The guess below is right for
                // buttons, which are round or capsule-shaped by construction,
                // and wrong for anything wide with a modest corner: a menu row
                // 30px tall got a radius of 18 and the ring came back a
                // capsule around a rectangle with a 10px corner.
                if (typeof target.keyboardRadius === "number"
                    && target.keyboardRadius >= 0)
                    return target.keyboardRadius + 3;

                if (island.view === "applications" && target instanceof MouseArea)
                    return 8;

                return (Math.min(target.width, target.height) + 6) / 2;
            }

            radius: ringRadius

            // An engaged continuous control wears a heavier ring: it has the
            // arrow keys, and a mode with no outward sign is a mode the user
            // cannot tell they are in — they would press Down expecting the
            // next control and watch a level move instead. The ring is the one
            // thing on screen that already says where the keystrokes are
            // going, so it is what says *how* they are going there, as more of
            // the same signal rather than a second one.
            color: island.engaged
                ? Qt.alpha(Config.foregroundColor, 0.16)
                : Qt.alpha(Config.foregroundColor, 0.08)
            border.width: island.engaged ? 2.5 : 1.5
            border.color: island.engaged
                ? Config.foregroundColor
                : Qt.alpha(Config.foregroundColor, 0.8)

            Behavior on border.width {
                NumberAnimation {
                    duration: Config.durationInstant
                    easing.type: Config.easingStandard
                }
            }

            z: 10
        }
    }

    // Tooltips, rendered above the panel and outside its clip. A sibling of
    // the pill declared after it, so it is never clipped by it and never
    // competes with it for input (the layer itself has no interactive
    // children — see OverlayLayer.qml)
    OverlayLayer {
        id: overlayLayer

        anchors.fill: parent
        z: 5

        // mapToItem() is not reactive, so the layer re-reads the source's
        // position whenever the island says the layout may have moved
        revision: island.layoutTick

        // The described control slides away during a view change, so hide
        // the bubble rather than chase it. Until the transition lifecycle
        // exists (phase 4) this is inferred from the conveyor still being in
        // flight toward its target.
        suppressed: !IslandService.shown
            || island.conveyor !== island.conveyorTarget
    }

    // Drop shadow behind the pill; mirrors its shape and size so the
    // shadow follows the pill's rounded corners
    RectangularShadow {
        id: pillShadow

        anchors.horizontalCenter: parent.horizontalCenter
        y: pill.y
        width: pill.width
        height: pill.height
        radius: pill.radius

        color: Qt.rgba(0, 0, 0, 0.4)
        blur: IslandService.view === "default" ? 30 : 16
        spread: 4
        offset: Qt.vector2d(0, 12)
        antialiasing: true

        // Render behind the pill itself
        z: -1

        opacity: IslandService.shown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Config.animationDuration; easing.type: Config.easingStandard } }
    }

    // The two floating stacks below the island. Both follow one arrangement:
    // they take the island's spot while it is hidden and are pushed below it
    // while it shows, moving with the same animation. Each `y` is the same
    // expression the window height measures from, minus the hidden-state lift,
    // so neither can disagree with the room the window reserved for it.
    //
    // Arriving notifications. Not an island view, and not an AlertService
    // alert either — their content and lifetime belong to the notification
    // server, so they own their own stack — but they live in the alert
    // *region* and behave like alerts: they appear without opening the island,
    // over whatever it happens to be showing, and leave on their own (DI-041).
    NotificationToast {
        id: toastStack

        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.max(Config.outerGap, island.toastStackTop - island.stacksLift)

        Behavior on y {
            NumberAnimation { duration: Config.animationDuration; easing.type: Config.easingStandard }
        }
    }

    // Alert / OSD cards, below the toasts
    AlertStack {
        id: alertStack

        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.max(Config.outerGap, island.alertStackTop - island.stacksLift)

        Behavior on y {
            NumberAnimation { duration: Config.animationDuration; easing.type: Config.easingStandard }
        }
    }
}
