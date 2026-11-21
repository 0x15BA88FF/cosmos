pragma Singleton

import Quickshell
import Quickshell.Hyprland
import QtQuick

import "../config"

Singleton {
    id: root

    // Hidden by default; opened by hovering the island area or via IPC
    property bool shown: false

    // Opened indefinitely via Super+I; only Super+I closes it
    property bool pinned: false

    // Whether the applications view is showing the system tray instead of pins
    property bool trayOpen: false

    // Which submenu the actions view is showing; "" is its main row
    property string actionsSub: ""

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
    readonly property var views: ["default", "workspaces", "applications", "actions"]

    readonly property string view: peeked !== "" ? peeked : views[viewIndex]

    // Idle time (no cursor, no input) before an unpinned island hides itself
    readonly property int idleDelay: 3000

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

    function show() {
        applyPendingReset();
        peekOpened = false;
        pinned = false;
        shown = true;
        updateIdle();
    }

    function pin() {
        show();
        pinned = true;
        idle.stop();
    }

    function hide() {
        pinned = false;
        shown = false;
        hovered = false;
        peekOpened = false;
        idle.stop();
        revert.stop();
        trayOpen = false;
        actionsSub = "";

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
    }

    function toggle() {
        // A peek-opened island doesn't count as shown: Super+I promotes it
        // to a pinned open on the default view instead of hiding it
        if (pinned)
            hide();
        else if (peekOpened)
            pin();
        else
            shown ? hide() : pin();
    }

    // Any input to the island keeps it open and debounces the peek countdown.
    // Input also takes over an auto-shown island so it no longer hides at
    // peek end but on the usual idle countdown.
    function interact() {
        peekOpened = false;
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

    // The idle countdown only runs while the island is open, unpinned and unhovered
    function updateIdle() {
        if (shown && !pinned && !hovered)
            idle.restart();
        else
            idle.stop();
    }

    // The peek countdown runs while the island is open and unhovered. The
    // cursor holds the peeked view in place and input restarts the countdown
    // instead of letting it cut off mid-interaction.
    function updateRevert() {
        if (shown && peeked !== "" && !hovered)
            revert.restart();
        else
            revert.stop();
    }

    // Switch to the next view in the cycle; the change lasts until the
    // island hides. The peeked view, not whichever view the cycled index
    // still waits on, counts as the current position — otherwise clearing
    // the peek and stepping the index would hop through the stale cycled
    // view on the way, bouncing the conveyor and the pill width
    function cycle() {
        if (!shown)
            return;

        const current = views.indexOf(view);
        peeked = "";
        viewIndex = (current + 1) % views.length;
        updateRevert();
    }

    // Switch to the previous view in the cycle; the change lasts until the
    // island hides. Counts the peeked view as the current position, like cycle
    function cycleUp() {
        if (!shown)
            return;

        const current = views.indexOf(view);
        peeked = "";
        viewIndex = (current - 1 + views.length) % views.length;
        updateRevert();
    }

    // Cycle the island's view in a direction: 1 to the next view, -1 to the
    // previous; wheel input is debounced so a single scroll gesture results
    // in one consistent cycle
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
            pinned = false;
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
            if (!root.pinned) {
                root.openCritical();
                root.criticalOpen = true;
            }
            return;
        }

        if (root.criticalOpen) {
            root.criticalOpen = false;
            root.hide();
        }
    }

    // Auto-open the workspaces view, pinned, while a critical window is pending
    function openCritical() {
        pin();
        viewIndex = 1; // "workspaces"
    }

    // Hovering the island area opens it; the cursor keeps both the island
    // and its current view state in place. Losing the cursor starts the
    // idle and peek countdowns.
    onHoveredChanged: {
        if (hovered && !shown)
            show();
        updateIdle();
        updateRevert();
    }

    Timer {
        id: idle
        interval: root.idleDelay
        onTriggered: root.hide()
    }

    // Delays the view reset until the pill has finished animating out
    Timer {
        id: resetView
        interval: Config.animationDuration + 20
        onTriggered: {
            root.peeked = "";
            root.viewIndex = 0;
        }
    }

    Timer {
        id: revert
        onTriggered: {
            // An island that was auto-shown by a peek hides again once the
            // peek ends, still showing the peeked view while it fades out
            if (root.peekOpened && !root.hovered) {
                root.hide();
                return;
            }

            root.peeked = "";
        }
    }

    // Coalesces scroll input into a single cycle: a scroll gesture can emit
    // several wheel events (flicks, smooth trackpads), and each of those used
    // to count as its own cycle, so the direction is captured once and applied
    // when the scroll settles
    Timer {
        id: scrollDebounce

        interval: 100
        repeat: false
        onTriggered: {
            const direction = root.scrollDirection;
            root.scrollDirection = 0;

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
}
