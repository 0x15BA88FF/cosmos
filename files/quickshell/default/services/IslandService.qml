pragma Singleton

import Quickshell
import Quickshell.Hyprland
import QtQuick

import "../config"

Singleton {
    id: root

    // Whether the island is open. Hovering the top edge shows a small notch
    // instead; `shown` means the real thing is up.
    property bool shown: false

    // Set while a notification surface needs the island on screen. Unlike a
    // pin this does not take the keyboard or dim the backdrop; the island
    // hides normally once the surface goes away.
    property bool forceVisible: false

    // The island is held open: no idle countdown, Escape or a right click on
    // the backdrop closes it, and the backdrop dims once it actually holds
    // the keyboard.
    //
    // Reached two ways, and which one matters:
    //
    //  - **a deliberate interaction** (clicking a control, scrolling) promotes
    //    a hover-opened island. You are using it, so it stays.
    //  - **Super+I** opens straight into it.
    //
    // There is no separate "pinned" concept any more: committing *is* pinning.
    property bool committed: false

    // Committed from the keyboard (Super+I) rather than from a click.
    //
    // This picks the focus policy, and it is the one place the two input
    // methods genuinely diverge. Measured: WlrKeyboardFocus.OnDemand gives
    // the keyboard *and* the pointer together, but only once the surface has
    // been clicked — the compositor grants focus on click. Someone who opened
    // the island with a keybind cannot click to grant it, so that path takes
    // the keyboard outright with Exclusive instead (which costs the pointer,
    // since Exclusive suppresses pointer delivery client-wide).
    //
    // So: opened by mouse -> OnDemand, and the click that commits it is the
    // same click that grants focus. Opened by keyboard -> Exclusive, keyboard
    // works immediately. Each input method serves whoever reached for it.
    property bool keyboardFirst: false

    // Whether the island actually holds the keyboard right now. Written by
    // IslandModule from Qt's own `activeFocus`, i.e. *observed* rather than
    // assumed — the dim reads this, so it can never claim the keyboard is
    // captured when it is not. Typing into an island that looked focused but
    // was not is how keystrokes used to leak into the app behind.
    property bool keyboardHeld: false

    // Whether the applications view is showing the system tray instead of pins
    property bool trayOpen: false

    // Which menu the island is showing, "" when none:
    //
    //  - "tray" — a tray item's own StatusNotifierItem menu, i.e. a DBusMenu
    //    published by the application.
    //  - "app"  — a pinned application's desktop actions.
    //
    // One surface renders both, because to the user they are one thing: the
    // menu behind an icon in the applications view. They differ only in where
    // the rows come from, so the island has one menu *level* rather than two
    // surfaces that would each need their own place in the back stack.
    property string menuKind: ""

    // What the menu belongs to: a StatusNotifierItem for "tray", a
    // DesktopEntry for "app". Held rather than copied — a tray item's menu
    // handle, title and icon are all live properties, and the surface renders
    // them as they change.
    property var menuTarget: null

    // Submenu trail inside a tray menu, as QsMenuHandles: empty is the item's
    // own root menu, one entry is a submenu of it, and so on. The surface
    // renders the last one; back() pops it. Desktop actions have no submenus,
    // so this stays empty for "app".
    property var menuPath: []

    readonly property bool menuOpen: root.menuKind !== ""

    // The media card is the pill morphed open by clicking the compact media
    // indicator. It is a state of the pill rather than a cycle view, so it is
    // left through the island's back gesture (Backspace, or a left click on
    // the backdrop) like any other surface — not by scrolling, which only
    // cycles now, and not by clicking the card itself.
    property bool mediaExpanded: false

    // The detailed status view is intentionally not a scroll-cycle view.
    // It is entered only through the compact system-status indicator.
    property bool statusOpen: false

    // The control centre owns the pill while it is open: quick settings —
    // radios, airplane mode, and the brightness, volume and microphone
    // sliders. Like statusOpen it is not a cycle view, and it is entered the
    // same way: through the compact indicator that summarises it, which for
    // this surface is the connectivity indicator.
    //
    // What is *inside* it — which slider has its device list expanded —
    // belongs to ControlService; this is only which surface the island is
    // showing, the same split launcherOpen has with LauncherService.
    property bool controlOpen: false

    // The clock panel owns the pill while it is open: the calendar, the
    // pomodoro, the timer, the world clocks and the alarms, one view at a time.
    // Like controlOpen it is not a cycle view, and it is entered the same way:
    // through the compact readout that summarises it, which for this surface is
    // the clock in the default view.
    //
    // What is *inside* it — which view, and where its calendar is looking —
    // belongs to ClockPanelService; this is only which surface the island is
    // showing.
    property bool clockOpen: false

    // The assistant owns the pill while it is open.
    //
    // Entered from the control centre's header, which is the one way in: the
    // assistant is a thing you *ask for*, so it sits with the actions rather
    // than behind a readout the way the control centre and the clock panel do.
    //
    // It has no service of its own, because there is nothing inside it to own
    // yet — no session, no history, no backend. The view says so for itself,
    // and that is the honest state of it: this flag exists so the surface is
    // reachable, keeps the pill while it is up and leaves through the island's
    // own back gesture like every other surface, rather than being special
    // once something does answer.
    property bool agentOpen: false

    // The omni launcher owns the pill while it is open: the island morphs into
    // it and back. Like statusOpen it is not a cycle view — it is entered
    // deliberately (Super tap, Super+Space, the launcher button) and never
    // arrived at by scrolling.
    //
    // What is *inside* the launcher — mode, query, selection — belongs to
    // LauncherService; this is only which surface the island is showing.
    property bool launcherOpen: false

    // Which surface the island was *spawned into*: "launcher",
    // "notifications", "media", "status", or "" when the island was opened as
    // itself (the notch, Super+I, a peek, a critical window).
    //
    // This is the floor of the back stack, and it is the one thing that makes
    // back mean the same thing everywhere. Every surface that morphs the pill
    // sits one level above whatever was already showing, so backing out of it
    // returns to that. But a surface that *is* the reason the island is on
    // screen has nothing behind it, so backing out of it leaves the island.
    //
    // One flag answers that for every surface. It used to be asked per
    // surface and answered slightly differently each time —
    // `launcherOpenedIsland` here, `NotificationService.islandWasShown`
    // there, and not at all for the status view or the media card, which
    // always dropped you onto a cycle view you never asked for.
    property string spawnSurface: ""

    // Whether a surface has morphed the pill away from the cycle views.
    //
    // These are exactly the levels back() retraces, and cycling is not a way
    // out of any of them — see cycle().
    readonly property bool morphOpen:
        root.launcherOpen || root.statusOpen || root.mediaExpanded
        || root.menuOpen || root.controlOpen || root.clockOpen
        || root.agentOpen || NotificationService.panelOpen

    // Speech-to-text sessions: while heldOpen is true the island stays
    // open on the speech view without cursor or input until the session
    // ends
    property bool heldOpen: false

    // The view speech-to-text sessions show
    readonly property string speechView: "speech"

    // Set when the island was opened by a peek rather than the cursor or a
    // keybind; the island hides again when that peek ends unless it is
    // hovered or receives input
    property bool peekOpened: false

    // Whether the cursor is currently over the island
    property bool hovered: false

    property int viewIndex: 0

    property string peeked: ""

    // How long the current peek lingers on its own, without input
    property int peekDelay: 1500

    // Cycle order — the conveyor in IslandModule slides views along this
    // list, so it works for any number of entries
    // The actions view used to be the fourth entry. Its actions are tiles in
    // the control centre now, so the cycle is three views of *status* — what
    // the machine is doing — and everything you can do *to* it is one surface
    // away behind the connectivity indicator.
    //
    // **Cell 0 holds the recording view instead of the default row while
    // something is being captured.** A capture is the one state in this shell
    // with a real cost attached to not noticing it, and the island's home
    // position is where it should say so — with the elapsed time, which is the
    // thing you actually go looking for.
    //
    // A *substitution* rather than a fourth entry, and the length is the same
    // either way, which is what keeps this to one line. `viewIndex` is an
    // index into this list, so an entry appearing or disappearing mid-session
    // would move the view out from under whoever was parked on it — start a
    // recording while on workspaces and the island would have slid to
    // applications. Swapping cell 0 cannot do that: the index still means what
    // it meant, the conveyor stays where it is, and the slot in that cell
    // simply becomes a different view (ViewSlot.cycleMember).
    //
    // The cost, stated plainly because it is the trade this makes: the default
    // row — clock, tray, media, status — is not in the cycle while a capture
    // runs. That is what "the recording view replaces it" means, and it is the
    // thing to revisit first if this ever feels wrong.
    readonly property var views: RecorderService.recording
        ? ["recording", "applications", "workspaces"]
        : ["default", "applications", "workspaces"]

    readonly property string view: {
        // The launcher outranks everything, peeks included. It holds the
        // keyboard and the user is typing into it, so a workspace switch or an
        // arriving notification must not pull the surface out from under them
        // mid-word — which is exactly what a peek does to every other view.
        if (root.launcherOpen)
            return "launcher";
        // A menu outranks a peek for the same reason the launcher does, one
        // step weaker: the user is clicking down a list of commands, and an
        // arriving notification or a workspace switch must not swap the
        // surface out from under the next click. It does *not* outrank the
        // launcher, because the launcher cannot be opened from inside a menu.
        if (root.menuOpen)
            return "menu";
        // The control centre joins the launcher and a menu above a peek, for
        // the same reason: its sliders are dragged and its device rows are
        // clicked, so an arriving notification or a workspace switch must not
        // pull the surface out from under a gesture in progress. It ranks
        // below a menu only because a menu cannot be opened from inside it.
        if (root.controlOpen)
            return "control";
        // The clock panel joins them above a peek on the same reasoning: its
        // views are scrolled between and its controls clicked, so an arriving
        // notification must not pull the surface out from under a gesture. It
        // ranks below the control centre only because the two cannot both be
        // open and the order has to be written down somewhere.
        if (root.clockOpen)
            return "clock";
        // The assistant is in here for the reason the panels are, and will be
        // more so once it answers: a surface being typed at or read must not be
        // taken away by an arriving notification. It ranks below the clock panel
        // only because no two of these can be open at once and the order has to
        // be written down somewhere.
        if (root.agentOpen)
            return "agent";
        if (peeked !== "")
            return peeked;
        if (root.statusOpen)
            return "status";
        // A speech session shows its view even when the cycled index still
        // waits on a regular view
        if (root.heldOpen)
            return root.speechView;
        return views[viewIndex];
    }

    // Idle time (no cursor, no input) before an uncommitted island hides
    // itself. Only ever applies to an ambient, hover-opened island: anything
    // the user actually touched is committed and does not count down at all.
    // 4s rather than 3s because the countdown starts the moment the cursor
    // leaves the island's own bounds, and glancing away briefly should not
    // cost you the panel.
    readonly property int idleDelay: 4000

    // How long a peek lingers after the last input before reverting
    readonly property int debounceDelay: 3000

    // How long a workspace switch peeks the workspaces view
    readonly property int workspacePeekDelay: 1500

    // Cycle direction while a scroll-driven cycle is being coalesced:
    // 1 to the next view, -1 to the previous, 0 when idle
    property int scrollDirection: 0

    // Whether the island was auto-opened on a critical window and is still
    // waiting for it to clear before handing the view back to the user
    property bool criticalOpen: false

    // Record the surface that is putting the island on screen.
    //
    // Every open* calls this *before* it shows anything, because the question
    // is "was the island already up?" and showing it destroys the question. A
    // surface opened onto an island that was already there claims nothing —
    // the floor stays wherever it was — which is also what makes re-entering
    // a surface that is already open harmless.
    //
    // Only hide() clears it, so it survives the applyPendingReset() that
    // show() runs on the way through. Clearing it there instead would wipe
    // the answer the caller had just recorded.
    function claimSpawn(name) {
        if (!root.shown)
            root.spawnSurface = name;
    }

    // Ambient open: hover, a peek, or a notification surface wanting the
    // island on screen. Not committed, so the idle countdown still runs and
    // the keyboard is left alone — keystrokes belong to whatever the user is
    // actually working in.
    function show() {
        applyPendingReset();
        peekOpened = false;
        committed = false;
        keyboardFirst = false;
        shown = true;
        updateIdle();
    }

    // Hold the island open. `fromKeyboard` selects the focus policy — see
    // `keyboardFirst` above.
    function commit(fromKeyboard) {
        if (!shown)
            show();

        committed = true;
        keyboardFirst = fromKeyboard === true;
        idle.stop();

        // Committing takes ownership of a transient peek, so the peek must
        // stop being transient. Without this, committing an island that a
        // workspace switch had peeked open left `peekOpened` set, and the
        // revert timer still fired `hide()` a second later — the island dimmed
        // and took focus and then vanished underneath the user.
        adoptPeek();
    }

    // Make the currently peeked view the real view, so there is nothing left
    // to revert to. Used when a peek stops being a peek because the user took
    // it over: the view they are looking at is the view they keep.
    function adoptPeek() {
        peekOpened = false;
        revert.stop();

        if (peeked === "")
            return;

        const at = views.indexOf(peeked);
        if (at >= 0)
            viewIndex = at;

        peeked = "";
    }

    // Super+I: open straight into a committed, keyboard-driven island
    function pin() {
        commit(true);
    }

    // Clicking the notch: open the island properly, committed, with the
    // backdrop dimmed. Pointer-first, so focus comes from the click that got
    // us here and both input methods work from the start.
    function openFromPointer() {
        commit(false);
        interact();
    }

    // Promote an uncommitted island (one a peek or a notification put on
    // screen) because the user did something in it. Called from interact(),
    // so every control's click and every scroll gesture commits without each
    // one having to remember to.
    function commitFromPointer() {
        if (!shown || committed)
            return;

        committed = true;
        keyboardFirst = false;
        idle.stop();
    }

    function hide() {
        committed = false;
        keyboardFirst = false;
        shown = false;
        heldOpen = false;
        forceVisible = false;
        // The next open answers this for itself, and leaving a stale surface
        // here would give the back stack a floor the user never spawned into
        spawnSurface = "";
        // Leave hovered to the island's hover handlers: resetting it here
        // while the cursor is still over the island would let the next
        // handler update reopen the island immediately after it closes
        peekOpened = false;
        idle.stop();
        revert.stop();
        scrollDebounce.stop();
        scrollDirection = 0;
        trayOpen = false;
        menuKind = "";
        menuTarget = null;
        menuPath = [];
        statusOpen = false;
        clockOpen = false;
        agentOpen = false;
        // The panels' own state goes with them — including the control
        // centre's pending device-pick close, which would otherwise fire into
        // the next open
        ControlService.reset();
        ClockPanelService.reset();
        NotificationService.closeSurfaces();

        // Keep showing the current view while the pill animates out; reset
        // to the default view only once that is over so the swap is never
        // seen
        resetView.restart();
    }

    // A re-shown island always starts on the default view
    function applyPendingReset() {
        resetView.stop();
        revert.stop();
        peeked = "";
        viewIndex = 0;

        // A fresh open from hidden starts compact; committing while already
        // shown keeps an expanded media card open
        if (!root.shown) {
            root.mediaExpanded = false;
            // Same reasoning, and it also collects a launcherOpen that the
            // resetView timer above was about to clear — stopping that timer
            // is what would otherwise leave the flag set into the next open
            root.launcherOpen = false;
            // And the control centre, for exactly the same reason
            root.controlOpen = false;
        }
    }

    // Super+I. A committed island closes; anything else — hidden, hovered
    // open, or peek-opened — becomes a committed keyboard-driven island.
    function toggle() {
        if (committed)
            hide();
        else
            pin();
    }

    function openStatus() {
        root.claimSpawn("status");
        if (!root.shown)
            root.show();
        root.statusOpen = true;
        root.interact();
    }

    // Keybind: the status view opens, and the same key closes it again by
    // taking the island off screen rather than dropping back to a cycle view.
    function toggleStatus() {
        if (root.statusOpen)
            root.hide();
        else
            root.openStatus();
    }

    // ---- the control centre ---------------------------------------------

    // Morph the pill into the quick settings panel.
    //
    // Committed rather than merely shown, unlike openStatus: the panel is
    // driven with the pointer *and* the keyboard — arrow keys move its
    // sliders, Escape leaves it — and an uncommitted island neither holds the
    // keyboard nor stops its own idle countdown, so a panel left alone for a
    // moment mid-adjustment would hide itself. `false` because the gesture
    // that opens it is a click, which is also what grants focus (see
    // keyboardFirst).
    function openControl() {
        root.claimSpawn("control");

        // Commit first: it may call show(), and show() clears a stale
        // controlOpen through applyPendingReset(). Setting the flag before
        // that would clear the open we are in the middle of performing — the
        // same ordering openLauncher() needs.
        root.commit(false);

        // One surface owns the pill. The control centre is taking it, so
        // anything else holding it has to let go.
        root.mediaExpanded = false;
        root.statusOpen = false;
        root.launcherOpen = false;
        root.closeMenu();
        NotificationService.closeSurfaces();

        ControlService.reset();
        root.controlOpen = true;
        root.interact();
    }

    // Leave the control centre. Where that lands depends on where it came
    // from — see spawnSurface.
    function closeControl() {
        if (!root.controlOpen)
            return;

        // An expanded device list goes with the panel, and the pending close
        // timer with it: a pick made just before the panel closed would
        // otherwise fire into the next time it opens.
        ControlService.reset();

        // The control centre put the island on screen, so leaving it takes the
        // island with it.
        //
        // controlOpen is deliberately *not* cleared on this path. It stays set
        // through the close fade so the panel fades out as itself, and
        // resetView clears it once the animation is over — the same trick
        // mediaExpanded and launcherOpen use, and for the same reason:
        // clearing it now would swap the default view's indicators in under a
        // pill that is still visibly a panel.
        if (root.spawnSurface === "control") {
            root.hide();
            return;
        }

        // The island was already up. Hand the pill back to the view it was
        // showing: clearing the flag drops `view` through to views[viewIndex],
        // which is still where the user left it, and the overlay cross-fades
        // out exactly as the status view does.
        root.controlOpen = false;
        root.interact();
    }

    function toggleControl() {
        if (root.controlOpen)
            root.closeControl();
        else
            root.openControl();
    }

    // Open the control centre on one of its three pages.
    //
    // `openControl()` resets the panel to Connect, which is where a fresh visit
    // belongs — so the page is set after it rather than instead of it, and this
    // adds nothing to what opening the panel means.
    //
    // It exists for the capture indicator in the default view. That used to
    // open the recording's *group* (`openActions("capture.video")`), which was
    // wrong in a way worth recording: a group is the panel's second level and
    // it replaces the first, so clicking "something is recording" took you to a
    // surface listing the recording's area, timer and microphone — with the
    // control that stops it slid out of the frame behind. Landing on the Tools
    // page puts the stop under the cursor instead, red and saying what it is
    // recording, which is what the indicator was pointing at.
    function openControlPage(name) {
        root.openControl();
        ControlService.showPage(String(name ?? ""));
    }

    // ---- icon menus (tray items and pinned applications) ----------------

    // Show a tray item's own menu, morphing the pill into it over the tray row
    // it was clicked in.
    //
    // No claimSpawn(): a menu can only be reached by clicking an icon in the
    // applications view, which means the island was already open and showing
    // that row, so a menu can never be the surface the island was spawned
    // into. The row stays the floor underneath it (trayOpen is left set),
    // which is what makes back() land on the tray again rather than on the
    // pins.
    function openTrayMenu(item) {
        if (!item || !item.hasMenu)
            return;

        root.trayOpen = true;
        root.menuPath = [];
        root.menuTarget = item;
        root.menuKind = "tray";
        root.interact();
    }

    // Show a pinned application's menu: launch it, its desktop actions, and
    // the windows it already has open. The pins row is the floor, so nothing
    // has to be set to keep it there — leaving the menu drops straight back to
    // the view it was opened from.
    function openAppMenu(entry) {
        if (!entry)
            return;

        // The window list is read on entry, not from inside the view's row
        // binding: making a fetch a side effect of evaluating a property is
        // the thing LauncherService.prepareMode() exists to avoid. The
        // compositor's own window events keep it fresh afterwards.
        WindowsService.refresh();

        root.menuPath = [];
        root.menuTarget = entry;
        root.menuKind = "app";
        root.interact();
    }

    // Leave the menu entirely, back to the row it was opened from
    function closeMenu() {
        if (!root.menuOpen)
            return;

        root.menuPath = [];
        root.menuTarget = null;
        root.menuKind = "";
        root.interact();
    }

    // Walk into a submenu. `handle` is the QsMenuHandle of the entry that owns
    // it — the entry object itself, since a menu entry *is* a handle.
    function enterMenu(handle) {
        if (!root.menuOpen || !handle)
            return;

        root.menuPath = root.menuPath.concat([handle]);
        root.interact();
    }

    // Pop one submenu. Returns false at the menu's own root, where the level
    // above is the icon row — back() turns that into closeMenu().
    function leaveMenu() {
        if (root.menuPath.length === 0)
            return false;

        root.menuPath = root.menuPath.slice(0, -1);
        root.interact();
        return true;
    }

    // A menu row did the thing it was there to do. That is the end of the
    // interaction rather than a step in it, so the island goes away — the same
    // call finishLauncher() makes, for the same reason: leaving the island
    // sitting open over whatever the row just started is its own small
    // annoyance.
    //
    // Checkable entries deliberately do not come through here; see the
    // activation handler in MenuView.
    function finishMenu() {
        hide();
    }

    // The tray item went away — the application quit with its menu on screen —
    // so the surface has nothing left to render. Called from the view, which is
    // what watches SystemTray's registry.
    function dropTrayMenu(items) {
        if (root.menuKind !== "tray")
            return;

        if (!items || items.indexOf(root.menuTarget) < 0)
            root.closeMenu();
    }

    // ---- the clock panel -------------------------------------------------
    //
    // Committed rather than merely shown, like the control centre and for the
    // same reason: the panel is scrolled, clicked and driven with the keyboard,
    // and an uncommitted island neither holds the keyboard nor stops its own
    // idle countdown — so a panel left alone for a moment mid-gesture would
    // hide itself.
    function openClock() {
        root.claimSpawn("clock");

        // Commit first: it may call show(), and show() clears a stale
        // clockOpen through applyPendingReset(). Setting the flag before that
        // would clear the open we are in the middle of performing — the same
        // ordering openControl() and openLauncher() need.
        root.commit(false);

        // One surface owns the pill. The clock panel is taking it, so anything
        // else holding it has to let go.
        root.mediaExpanded = false;
        root.statusOpen = false;
        root.launcherOpen = false;
        root.controlOpen = false;
        root.closeMenu();
        NotificationService.closePanel();

        ClockPanelService.enter();
        root.clockOpen = true;
        root.interact();
    }

    function closeClock() {
        if (!root.clockOpen)
            return;

        // The panel is what put the island on screen, so leaving it leaves the
        // island — the same rule every other surface follows through
        // spawnSurface, applied by the one function that knows it.
        if (root.spawnSurface === "clock") {
            root.hide();
            return;
        }

        root.clockOpen = false;
        ClockPanelService.reset();
        root.interact();
    }

    function toggleClock() {
        if (root.clockOpen)
            root.closeClock();
        else
            root.openClock();
    }

    // ---- the assistant ---------------------------------------------------
    //
    // The same three functions every other surface has, following the clock
    // panel's shape exactly — commit before setting the flag, let go of
    // whatever held the pill, and leave through spawnSurface.
    //
    // It is reached from the control centre's header, so in practice the
    // control centre is what the island was already showing and `closeAgent`
    // lands back on the cycle view behind it rather than closing the island.
    // The spawnSurface branch is still here because a keybind or
    // `island openAgent` can make this the surface the island was spawned
    // into, and then there is nothing behind it (see spawnSurface).
    //
    // Committed rather than merely shown, like the two panels: once there is
    // something to ask, this is a surface that gets typed into, and an
    // uncommitted island neither holds the keyboard nor stops its own idle
    // countdown.
    function openAgent() {
        root.claimSpawn("agent");

        // Commit first: it may call show(), and show() clears a stale
        // agentOpen through applyPendingReset(). Setting the flag before that
        // would clear the open we are in the middle of performing — the same
        // ordering openControl() and openClock() need.
        root.commit(false);

        // One surface owns the pill. The assistant is taking it, so anything
        // else holding it has to let go.
        root.mediaExpanded = false;
        root.statusOpen = false;
        root.launcherOpen = false;
        root.controlOpen = false;
        root.clockOpen = false;
        root.closeMenu();
        NotificationService.closePanel();

        root.agentOpen = true;
        root.interact();
    }

    function closeAgent() {
        if (!root.agentOpen)
            return;

        if (root.spawnSurface === "agent") {
            root.hide();
            return;
        }

        root.agentOpen = false;
        root.interact();
    }

    function toggleAgent() {
        if (root.agentOpen)
            root.closeAgent();
        else
            root.openAgent();
    }

    // ---- the omni launcher ----------------------------------------------

    // Open the launcher, morphing the island into it. `modeId` is the mode to
    // start in — omitted or "" means the base view, which lists the modes.
    //
    // `fromKeyboard` picks the focus policy exactly as commit() does: a
    // keybind has no click to grant focus so it must take the keyboard
    // outright, while the launcher button was itself clicked on an island that
    // already holds focus. It matters more here than anywhere else in the
    // island, because a launcher that does not have the keyboard is a text
    // field that silently drops what you type into the window behind it.
    function openLauncher(modeId, fromKeyboard) {
        // Answered once, when the launcher actually opens: re-opening it into
        // another mode while it is already up (the `launcher mode` IPC) must
        // not re-answer it, or a launcher that *did* put the island on screen
        // would start believing it had been opened from one and refuse to take
        // the island away again on the way out. claimSpawn() gives that for
        // free — the island is already shown, so the claim is a no-op.
        //
        // Called before commit(), which may call show().
        root.claimSpawn("launcher");

        // Commit first: it may call show(), and show() clears a stale
        // launcherOpen through applyPendingReset(). Setting the flag before
        // that would clear the open we are in the middle of performing.
        commit(fromKeyboard !== false);

        // One surface owns the pill. The launcher is taking it, so anything
        // else holding it has to let go.
        root.mediaExpanded = false;
        root.statusOpen = false;
        root.controlOpen = false;
        ControlService.reset();
        root.closeMenu();
        NotificationService.closeSurfaces();

        LauncherService.reset(modeId);
        root.launcherOpen = true;
        interact();
    }

    // Leave the launcher. Where that lands depends on where it came from —
    // see spawnSurface.
    function closeLauncher() {
        if (!root.launcherOpen)
            return;

        // The launcher put the island on screen, so leaving it takes the
        // island with it.
        //
        // launcherOpen is deliberately *not* cleared on this path. It stays
        // set through the close fade so the launcher fades out as itself, and
        // resetView clears it once the animation is over — the same trick
        // mediaExpanded uses, and for the same reason: clearing it now would
        // swap the default view's indicators in under a pill that is still
        // visibly a launcher.
        if (root.spawnSurface === "launcher") {
            hide();
            return;
        }

        // The island was already up. Hand the pill back to the view it was
        // showing: clearing the flag drops `view` through to views[viewIndex],
        // which is still where the user left it, and the overlay cross-fades
        // out exactly as the status view does.
        root.launcherOpen = false;
        root.interact();
    }

    // The launcher did the thing it was opened to do — an app was launched, a
    // command run. That is the end of the interaction rather than a step in
    // it, so the island goes away entirely.
    //
    // Deliberately *not* closeLauncher(): this is the one path that ignores
    // spawnSurface. Backing out of the launcher returns you to the
    // island you came from, because you are still using the island; launching
    // something means you are done with it, and leaving the island sitting
    // open over the app that just started would be its own small annoyance.
    function finishLauncher() {
        if (!root.launcherOpen)
            return;

        hide();
    }

    function toggleLauncher(modeId) {
        if (root.launcherOpen)
            closeLauncher();
        else
            openLauncher(modeId, true);
    }

    // Morph the pill into the expanded media card; opening from hidden goes
    // through show() first so the card never appears on an invisible island
    function expandMedia() {
        if (!MediaService.player)
            return;

        root.claimSpawn("media");

        if (!root.shown)
            root.show();

        root.mediaExpanded = true;
        root.interact();
    }

    // Morph the card back into the compact pill without closing the island
    function collapseMedia() {
        if (!root.mediaExpanded)
            return;

        root.mediaExpanded = false;
        root.interact();
    }

    // Any input to the island keeps it open and debounces the peek countdown.
    // Input also takes over an auto-shown island so it no longer hides at
    // peek end but on the usual idle countdown.
    function interact() {
        peekOpened = false;

        // A deliberate interaction holds the island open. This is what makes
        // "click it and it stays" work everywhere without each control
        // opting in — every control's click handler and the scroll gesture
        // already route through here.
        commitFromPointer();

        updateIdle();
        extendPeek(debounceDelay);
    }

    // Active input related to the peeked view keeps deferring the revert by
    // ms; the view only reverts once the input stops
    function extendPeek(ms) {
        if (peeked !== "") {
            revert.interval = ms;
            updateRevert();
        }
    }

    // The idle countdown only runs while the island is open, unpinned,
    // unhovered, not held open for a session and not forced by a
    // notification surface
    function updateIdle() {
        if (shown && !committed && !hovered && !heldOpen && !forceVisible)
            idle.restart();
        else
            idle.stop();
    }

    // The peek countdown runs while the island is open and unhovered. The
    // cursor holds the peeked view in place and input restarts the countdown
    // instead of letting it cut off mid-interaction.
    function updateRevert() {
        if (shown && peeked !== "" && !hovered && !heldOpen)
            revert.restart();
        else
            revert.stop();
    }

    // Position in the conveyor list. -1 for anything that is not a cycle view,
    // which is every overlay surface: they do not ride the conveyor, they
    // replace it (see ViewSlot.overlayActive).
    function viewCycleIndex(name) {
        return views.indexOf(name);
    }

    // Switch to the next view in the cycle; the change lasts until the
    // island hides. The peeked view, not whichever view the cycled index
    // still waits on, counts as the current position — otherwise clearing
    // the peek and stepping the index would hop through the stale cycled
    // view on the way, bouncing the conveyor and the pill width. An
    // explicit cycle leaves the recording view behind, so scrolling away
    // moves the island back to the regular views
    function cycle() {
        if (!shown)
            return;

        // Cycling only ever cycles. A morph surface — the launcher, the
        // notification centre, the media card, the status view — owns the
        // pill while it is up, and cycling is a gesture of the cycle views
        // underneath it, so it does nothing here.
        //
        // It used to back out of them instead: the media card folded and the
        // status view closed on the first cycle input. That made one gesture
        // mean two things depending on what was showing, and it meant a
        // stray scroll — which a touchpad produces easily — threw away the
        // surface you were reading. Back is Backspace and a click on the
        // backdrop, in every surface, and nothing else performs it.
        if (root.morphOpen)
            return;

        const current = viewCycleIndex(view);
        peeked = "";
        viewIndex = (current + 1) % views.length;
        updateRevert();
    }

    // Switch to the previous view in the cycle; the change lasts until the
    // island hides. Counts the peeked view as the current position, like cycle
    function cycleUp() {
        if (!shown)
            return;

        // See cycle()
        if (root.morphOpen)
            return;

        const current = viewCycleIndex(view);
        peeked = "";
        viewIndex = (current - 1 + views.length) % views.length;
        updateRevert();
    }

    // ---- the actions ------------------------------------------------------

    // Open the control centre with one group of actions expanded: the IPC's way
    // in (`ipc call actions open capture.video`), the shape a keybind onto one
    // group wants, and what a strip calls when a node inside it is itself a
    // group.
    //
    // This is all that is left of the actions view's navigation. The view had a
    // path through the catalogue, one level per submenu entered, with its own
    // enter/leave/reset and a place in the back stack; the panel has one
    // expanded group at a time and ControlService holds which. The tree is
    // still a tree — the launcher lists it depth-first, and `actions run <id>`
    // reaches any leaf — but nothing *navigates* it any more, which is the
    // whole of what merging the two surfaces removed.
    function openActions(actionId) {
        // openControl() claims the spawn surface, commits the island and takes
        // the pill off whatever else was holding it — all of which this needs
        // and none of which it should repeat.
        root.openControl();

        // A group only; running a leaf by id is `actions run`, and expanding
        // something that is not a group would leave the strip empty.
        const node = ActionsService.node(String(actionId ?? ""));
        ControlService.openGroup(node !== null && node.kind === "submenu"
            ? node.actionId : "");

        root.interact();
    }

    // Back out one level, wherever the island is.
    //
    // This is the entire back stack and the only implementation of it.
    // Backspace, a right click on the dim backdrop and the `back` IPC all come
    // through here, so no two of them can disagree about where back goes.
    // Nothing else performs a back: no surface carries a back button, the
    // island's own empty space does not, and cycling does not double as one.
    //
    // Returns true when there was a level to leave. Returns false when there
    // is nothing behind the island any more, which happens two ways — a bare
    // cycle view with no submenu open, or the surface the island was spawned
    // into (see spawnSurface). Both mean the same thing to every caller:
    // close the island. So "back past the beginning" and "close" stay one
    // decision, made in one place.
    function back() {
        // The launcher's own levels first: back retraces the modes it was
        // entered through, including the ones Tab walked into.
        if (root.launcherOpen) {
            if (LauncherService.goBack()) {
                root.interact();
                return true;
            }

            // The trail is empty, so this is a step out of the launcher
            // itself — and out of the island too, if the launcher is what put
            // it on screen.
            if (root.spawnSurface === "launcher")
                return false;

            root.closeLauncher();
            return true;
        }

        if (NotificationService.panelOpen) {
            if (root.spawnSurface === "notifications")
                return false;

            NotificationService.closePanel();
            return true;
        }

        if (root.mediaExpanded) {
            if (root.spawnSurface === "media")
                return false;

            root.collapseMedia();
            return true;
        }

        if (root.statusOpen) {
            if (root.spawnSurface === "status")
                return false;

            root.statusOpen = false;
            root.interact();
            return true;
        }

        // The control centre's own level first: an expanded device list is a
        // step inside the panel, so backing out of it lands on the panel
        // rather than skipping past it to whatever is behind.
        if (root.controlOpen) {
            // Either expansion: a device list under a slider, or an action's
            // options under the grid. One call, so the key and the backdrop
            // cannot disagree about which of them "back" means.
            if (ControlService.inlineOpen) {
                ControlService.closeInline();
                root.interact();
                return true;
            }

            if (root.spawnSurface === "control")
                return false;

            root.closeControl();
            return true;
        }

        // The clock panel's *pages* are not a level — they are a pager, and
        // paging is not a stack (see ClockPanelService.cyclePage: it clamps
        // rather than wrapping, and the tab rail is how you move between them).
        // But two of the pages have a mode inside them, and a mode is exactly
        // what back means: the alarms page's add form, and the notes page's
        // editor. Peeled before the panel itself, innermost first, so back out
        // of a half-written alarm lands on the alarm list rather than throwing
        // the panel away with it.
        //
        // Closing the note editor is a plain flag change here and not a call
        // into the view, because the view watches that flag: ClockNotes writes
        // the field through and discards an empty note on every route out,
        // which is what makes this one safe to do from a service that has never
        // heard of a text field.
        if (root.clockOpen && ClockPanelService.alarmFormOpen) {
            ClockPanelService.closeAlarmForm();
            root.interact();
            return true;
        }

        if (root.clockOpen && ClockPanelService.noteOpen !== 0) {
            ClockPanelService.closeNote();
            root.interact();
            return true;
        }

        // Nothing open inside it: back leaves the panel, or the island when the
        // panel is what put it there.
        if (root.clockOpen) {
            if (root.spawnSurface === "clock")
                return false;

            root.clockOpen = false;
            ClockPanelService.reset();
            root.interact();
            return true;
        }

        // The assistant is one level with nothing inside it, which is the whole
        // of what back means here today. A conversation to step out of is the
        // first thing that would change this, and it would change it here
        // rather than anywhere else.
        if (root.agentOpen) {
            if (root.spawnSurface === "agent")
                return false;

            root.agentOpen = false;
            root.interact();
            return true;
        }

        // A menu's own levels come before the icon row it sits on: each
        // submenu is a step, and the step out of the root menu lands on the
        // row the icon was clicked in rather than skipping it.
        if (root.menuOpen) {
            if (root.leaveMenu())
                return true;

            root.closeMenu();
            return true;
        }

        // The tray row is deliberately *not* a level: it is a swap inside the
        // applications view, not a surface on top of it, so back steps past it
        // to whatever is behind that view. Its chevron is the only way in and
        // the only way out, which keeps leaving the tray one gesture rather
        // than two that can disagree about where it goes.

        // A speech session holds the island on its own view; back ends the
        // session and lets the island return to whatever it was showing
        if (root.heldOpen) {
            root.stopSpeech();
            root.interact();
            return true;
        }

        return false;
    }

    // Cycle the island's view in a direction: 1 to the next view, -1 to the
    // previous; wheel input is debounced so a single scroll gesture results
    // in one consistent cycle. It only ever cycles — backing out belongs to
    // back() and the two gestures that mean it.
    function cycleScroll(direction) {
        if (!shown)
            return;

        scrollDirection = direction > 0 ? 1 : -1;
        scrollDebounce.restart();
    }

    // Temporarily show a view; ms is how long it lingers once the cursor is
    // gone and input stops. While hidden the island auto-shows for the peek
    // and hides again when the peek ends. Only cycle views can be peeked;
    // anything outside the list (e.g. "agent") is not peekable
    function peek(name, ms) {
        if (!views.includes(name))
            return;

        // The launcher, a menu and the control centre all outrank a peek in
        // the view chain anyway, so a peek taken while one is open would be
        // invisible — and then surface the moment it closed, leaving the
        // island on a view the user never asked for. Drop it instead.
        if (root.launcherOpen || root.menuOpen || root.controlOpen)
            return;

        // A peek that auto-shows the island applies the view swap while the
        // island is still hidden: the conveyor snaps into place without
        // animating (see the Behavior on conveyor) and the pill then opens
        // straight at the peeked view's width, instead of expanding at the
        // previous view's width first and sliding down to the peeked one
        if (!shown) {
            applyPendingReset();
            peekOpened = true;
            peeked = name;
            peekDelay = ms;
            revert.interval = ms;
            committed = false;
            keyboardFirst = false;
            shown = true;
            updateIdle();
            updateRevert();
            return;
        }

        peeked = name;
        peekDelay = ms;
        revert.interval = ms;
        updateRevert();
    }

    // Critical windows: open the workspaces view pinned while one is pending,
    // then close again once it is resolved — or leave it to the user to unpin
    function evaluateCritical() {
        if (WorkspacesService.hasCritical()) {
            if (!root.committed) {
                // Set the flag before pinning so the dim backdrop and
                // keyboard mode, which read it, never activate for this
                // automatic open
                root.criticalOpen = true;
                root.openCritical();
            }
            return;
        }

        if (root.criticalOpen) {
            root.criticalOpen = false;
            root.hide();
        }
    }

    // Auto-open the workspaces view while a critical window is pending. Held
    // open but *not* keyboard-first: an automatic open must never take the
    // keyboard out from under whatever the user is typing in, and because it
    // never holds focus the backdrop never dims for it either — both now fall
    // out of the model instead of needing their own exclusion.
    function openCritical() {
        commit(false);
        viewIndex = views.indexOf("workspaces");
    }

    // Speech-to-text session: hold the island open on the speech view without
    // cursor or input until stopSpeech. The view wins over the cycled index
    // while it runs (see `view`), so the pill opens straight onto the speech
    // slot however the session was started — the tile in the control centre,
    // `actions run speech`, or a keybind.
    function startSpeech() {
        if (!root.heldOpen) {
            root.heldOpen = true;
            updateIdle();
            updateRevert();
            if (!root.shown && !root.committed)
                root.show();
        }
    }

    // End the held session; returns the island to its usual open rules
    function stopSpeech() {
        if (!root.heldOpen)
            return;

        root.heldOpen = false;
        updateIdle();
        updateRevert();
    }

    // Hovering the island area opens it; the cursor keeps both the island
    // and its current view state in place. Losing the cursor starts the
    // idle and peek countdowns.
    onHoveredChanged: {
        // Hover no longer opens the island. It reveals the notch (see
        // IslandModule), and clicking that is what opens it — so the island
        // only ever appears in full because the user asked for it, and it
        // appears already committed and dimmed rather than in a timed
        // half-state the user never requested.
        //
        // Still tracked, because an island auto-shown by a peek, a
        // notification or a speech session *is* uncommitted and does use the
        // cursor to hold itself open.
        updateIdle();
        updateRevert();
    }

    // A notification surface asks for the island to appear without a pin or
    // keyboard focus; once it clears, the normal idle rules take over again.
    onForceVisibleChanged: {
        if (forceVisible && !shown)
            show();
        updateIdle();
        updateRevert();
    }

    Timer {
        id: idle
        interval: root.idleDelay
        onTriggered: {
            // The cursor, a held session or a notification surface keeps
            // the island open even if this fired on the same frame that
            // either became active
            if (!root.hovered && !root.heldOpen && !root.forceVisible)
                root.hide();
        }
    }

    // Delays the view reset until the pill has finished animating out
    Timer {
        id: resetView
        interval: Config.animationDuration + 20
        onTriggered: {
            root.peeked = "";
            root.viewIndex = 0;
            // The expanded card stays through the close fade so the pill
            // fades as one shape, then parks compact for the next open
            root.mediaExpanded = false;
            // The launcher likewise — see closeLauncher()
            root.launcherOpen = false;
            // And the control centre — see closeControl()
            root.controlOpen = false;
        }
    }

    Timer {
        id: revert
        onTriggered: {
            // The cursor, a held session or a notification surface keeps
            // the peeked view in place
            if (root.hovered || root.heldOpen || root.forceVisible)
                return;

            // An island that was auto-shown by a peek hides again once the
            // peek ends, still showing the peeked view while it fades out
            if (root.peekOpened) {
                root.hide();
                return;
            }

            root.peeked = "";
        }
    }

    // Coalesces scroll input into a single action: a scroll gesture can emit
    // several wheel events (flicks, smooth trackpads), and each of those used
    // to count as its own cycle, so the direction is captured once and applied
    // when the scroll settles.
    //
    // One action, and it is always a cycle. This used to try back() first and
    // only cycle if that found nothing to leave, which is what made scrolling
    // unpredictable: the same flick cycled a view, folded the media card, or
    // closed the status view depending on what happened to be open, and on a
    // touchpad it was easy to do by accident.
    Timer {
        id: scrollDebounce

        interval: 100
        repeat: false
        onTriggered: {
            const direction = root.scrollDirection;
            root.scrollDirection = 0;

            if (direction === 0)
                return;

            if (direction > 0)
                cycle();
            else if (direction < 0)
                cycleUp();
        }
    }

    // Shared handling for workspace navigation: switching the focused
    // workspace and toggling a special workspace behave the same for the
    // island — active input that keeps it open and peeks the workspaces view
    function handleWorkspaceSwitch() {
        root.updateIdle();

        // While a critical window auto-opened the workspaces view pinned,
        // a switch just moves the critical window's target along
        if (root.criticalOpen) {
            return;
        }

        // The focused-workspace view should follow the switch whatever
        // view is displayed, so drive the peek off the peeking state
        // rather than the view name
        if (root.peeked === "workspaces") {
            // Already peeking: extend with the peek's own short duration
            // so it reverts shortly after the switching stops
            root.extendPeek(root.peekDelay);
        } else {
            // Otherwise, peek the workspaces view (auto-showing the
            // island if it was hidden); works from any cycled view too
            root.peek("workspaces", workspacePeekDelay);
        }
    }

    Connections {
        target: Hyprland

        function onFocusedWorkspaceChanged() {
            root.handleWorkspaceSwitch();
        }

        function onRawEvent(event) {
            // Special workspaces are overlays: toggling one never changes the
            // focused workspace, so Hyprland announces it via activespecial
            // events instead of focused-workspace changes
            if (event.name === "activespecial" || event.name === "activespecialv2")
                root.handleWorkspaceSwitch();

            // Workspace state (urgent flags included) can change without a
            // focused-workspace switch, so re-evaluate critical windows
            root.evaluateCritical();
        }
    }

    // A track ending can take the player away entirely; fold the card back
    // to the compact pill rather than leaving it open on an empty player
    Connections {
        target: MediaService

        function onPlayerChanged() {
            if (MediaService.player === null)
                root.mediaExpanded = false;
        }
    }
}
