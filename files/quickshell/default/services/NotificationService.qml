pragma Singleton

import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Notifications
import QtQuick

import "../config"

// Owns the desktop notification server and the small amount of state the
// island needs on top of it: do-not-disturb, the cards currently shown as
// toasts, and whether the notification panel is open.
Singleton {
    id: root

    property bool dnd: false

    // The panel is the island's notification surface, not a cycle view: the
    // pill morphs into it and the island stays forced open while shown.
    property bool panelOpen: false

    // Whether the island was already on screen when the centre was opened,
    // captured at that moment because opening the centre *puts* it on screen
    // and the answer is gone a line later.
    //
    // What it is for: the centre's close button goes back where you came
    // from. Opened from the island, closing the centre returns you to the
    // view you left (the island was already there, and it stays). Opened
    // from a keybind or a script with nothing up, the centre is the only
    // reason the island is on screen at all — so closing it takes the island
    // with it rather than leaving a pill behind that you never asked for.
    property bool islandWasShown: false

    // Notification objects currently rendered as toasts, newest first. They
    // stay tracked so a dismissed toast also leaves the panel; a toast that
    // times out is expired so its sender learns it was never seen.
    //
    // Unlike the panel, this has nothing to do with the island: the toasts are
    // an alert surface floating below it (modules/notifications/
    // NotificationToast.qml), so they show with the island closed, leave it on
    // whatever view it was on, and outlive it being hidden (DI-041).
    property var toasts: []

    // Arrival times by notification id, for the cards' relative timestamps.
    // Notification ids are also monotonic, so grouping uses them for order.
    property var arrivalTimes: ({})

    // Notifications whose card is playing its exit animation, by id, each
    // mapped to what should happen to it when the animation is over:
    // "dismiss" (the user got rid of it) or "expire" (a toast ran out, and
    // its sender is told it was never seen).
    //
    // The card owns the animation but the *fact* lives here, because neither
    // list a card is drawn from survives being changed: `toasts` and `groups`
    // are plain arrays, so a Repeater over either rebuilds every delegate the
    // moment one entry goes. A card halfway out whose neighbour left first
    // would be destroyed and rebuilt from scratch — popping back to full size
    // with a fresh lifespan — so what it reads to know it is leaving has to
    // outlive the item. It is also what lets finishClosing() take every
    // finished card out in one change rather than one model edit per card,
    // each one interrupting the rest.
    property var closingIds: ({})

    function isClosing(n) {
        return n !== null && n !== undefined
            && root.closingIds[n.id] !== undefined;
    }

    // Starts a card's exit. The card animates, then calls finishClosing().
    function beginClosing(n, expiry) {
        if (!n || root.closingIds[n.id] !== undefined)
            return;

        const next = Object.assign({}, root.closingIds);
        next[n.id] = expiry === true ? "expire" : "dismiss";
        root.closingIds = next;
    }

    // Takes out everything that was on its way out, in one go. Called by the
    // first card to finish its exit; any that started within an animation of
    // it are close enough to done to leave with it, and leaving together is
    // what keeps one card's removal from resetting the others.
    function finishClosing() {
        const how = root.closingIds;
        if (Object.keys(how).length === 0)
            return;

        const list = server.trackedNotifications.values.slice();
        for (let i = 0; i < list.length; i++) {
            const n = list[i];
            if (!n || how[n.id] === undefined)
                continue;

            if (how[n.id] === "expire")
                root.expireToast(n);
            else
                root.dismiss(n);
        }

        // Emptied last, not first. Every card reads whether it is leaving out
        // of this map, and clearing it before the notifications are actually
        // gone makes each of them read as "not leaving after all" for the few
        // frames the removals take — cards fading back in on their way out.
        // By here none of them exist to read it.
        root.closingIds = ({});
    }

    // Bumped when a notification's metadata changes so the group binding
    // recomputes. Notification property updates do not emit `notification`.
    property int notificationTick: 0

    readonly property alias server: server

    readonly property var tracked: server.trackedNotifications.values
    readonly property int count: tracked.length
    readonly property bool hasCritical: tracked.some(
        n => n && n.urgency === NotificationUrgency.Critical)
    readonly property int clearableCount: tracked.filter(
        n => n && n.urgency !== NotificationUrgency.Critical).length
    readonly property bool toastActive: !panelOpen && toasts.length > 0

    // Tracked notifications grouped by sending application. Groups with a
    // critical member sort first; inside a group the newest notification
    // leads. The array is rebuilt whenever the tracked set changes.
    readonly property var groups: {
        const tick = root.notificationTick;
        const list = server.trackedNotifications.values;
        const order = [];
        const byKey = {};

        for (let i = 0; i < list.length; i++) {
            const n = list[i];
            if (!n)
                continue;

            const key = n.desktopEntry !== "" ? n.desktopEntry
                : n.appName !== "" ? n.appName : "other";

            let group = byKey[key];
            if (!group) {
                group = {
                    key: key,
                    appName: n.appName !== "" ? n.appName : "Notification",
                    appIcon: n.appIcon,
                    notifications: [],
                    count: 0,
                    hasCritical: false,
                };
                byKey[key] = group;
                order.push(key);
            }

            group.notifications.push(n);
            if (n.appName !== "")
                group.appName = n.appName;
            if (n.appIcon !== "")
                group.appIcon = n.appIcon;
            if (n.urgency === NotificationUrgency.Critical)
                group.hasCritical = true;
        }

        const out = [];
        for (let i = 0; i < order.length; i++) {
            const group = byKey[order[i]];
            group.notifications.sort((a, b) => b.id - a.id);
            group.count = group.notifications.length;
            out.push(group);
        }

        out.sort((a, b) => {
            if (a.hasCritical !== b.hasCritical)
                return a.hasCritical ? -1 : 1;
            return b.notifications[0].id - a.notifications[0].id;
        });

        return out;
    }

    // How long a toast stays up. The installed Quickshell documents
    // expireTimeout as seconds, but its D-Bus Notify path stores the wire
    // value (milliseconds) unchanged, so accept both encodings.
    function toastTimeout(n) {
        if (!n)
            return 0;

        if (n.urgency === NotificationUrgency.Critical)
            return 0;

        const requested = n.expireTimeout;
        if (!(requested > 0))
            return n.urgency === NotificationUrgency.Low
                ? Config.notificationLowToastDuration
                : Config.notificationToastDuration;

        const ms = requested < 1000 ? requested * 1000 : requested;
        return Math.max(800, Math.round(ms));
    }

    function relativeTime(id, now) {
        const arrived = root.arrivalTimes[id];
        if (!arrived)
            return "now";

        const seconds = Math.max(1, Math.floor((now - arrived) / 1000));
        if (seconds < 60)
            return "now";
        const minutes = Math.floor(seconds / 60);
        if (minutes < 60)
            return minutes + "m";
        const hours = Math.floor(minutes / 60);
        if (hours < 24)
            return hours + "h";
        return Math.floor(hours / 24) + "d";
    }

    function shouldToast(n) {
        if (root.panelOpen)
            return false;
        return n.urgency === NotificationUrgency.Critical || !root.dnd;
    }

    function addToast(n) {
        let next = root.toasts.filter(t => t.id !== n.id);
        next.unshift(n);
        if (next.length > Config.notificationMaxToasts)
            next = next.slice(0, Config.notificationMaxToasts);
        root.toasts = next;
    }

    function removeToast(n) {
        if (!n)
            return;

        const id = n.id;
        const next = root.toasts.filter(t => t.id !== id);
        if (next.length === root.toasts.length)
            return;

        root.toasts = next;
    }

    function clearToasts() {
        toastClear.stop();
        root.toasts = [];
    }

    // Opening the centre takes the toasts off screen, but the list is emptied
    // a beat later rather than on the frame it opens: `toastActive` goes false
    // the instant the panel does, which is what the stack fades on, and
    // destroying the cards first leaves nothing there to fade — they blink out
    // from under the pill while it is still morphing. The notifications
    // themselves are untouched either way; they are in the panel now.
    Timer {
        id: toastClear

        interval: Config.animationDuration + 20
        repeat: false

        onTriggered: root.toasts = [];
    }

    // Dismiss a notification on the user's behalf. Quickshell destroys the
    // object after its closed handlers run, so drop it from the toast list
    // first.
    function dismiss(n) {
        if (!n)
            return;

        root.removeToast(n);
        n.dismiss();
    }

    // A toast ran out: expire it so the sender is told it was not seen.
    function expireToast(n) {
        if (!n)
            return;

        root.removeToast(n);
        n.expire();
    }

    // Only the notification *centre* needs the island on screen: it is the
    // pill, morphed, so there is nothing to show it in otherwise.
    //
    // Toasts deliberately do not appear here. They float below the island as
    // their own stack, in the island window — which is always mapped — so they
    // show with the island closed and never force it open. Forcing it open was
    // the island being hijacked by every arriving notification: it dropped
    // whatever view you were on, widened, and sat there until the toast timed
    // out (DI-041).
    function syncVisibility() {
        const on = root.panelOpen;
        if (IslandService.forceVisible !== on)
            IslandService.forceVisible = on;
    }

    function openPanel() {
        // Read before syncVisibility, which is what shows the island
        root.islandWasShown = IslandService.shown;
        root.panelOpen = true;
        // Fades the stack out first; see toastClear
        toastClear.restart();
        root.syncVisibility();
        IslandService.interact();
    }

    function closePanel() {
        if (!root.panelOpen)
            return;

        // A centre closed again inside the fade leaves the toasts it was
        // about to clear on screen, where they fade back in; they are still
        // live notifications and nothing has happened to them
        toastClear.stop();
        root.panelOpen = false;
        root.syncVisibility();
        IslandService.interact();
    }

    function togglePanel() {
        if (root.panelOpen)
            root.closePanel();
        else
            root.openPanel();
    }

    // Close the centre and go back where you came from: to the island if that
    // is where the centre was opened from, or off screen entirely if the
    // centre is what put the island there (see islandWasShown).
    //
    // Separate from closePanel(), which is only ever "the centre is no longer
    // open" and is what Escape and the scroll gesture back out through —
    // those mean "up one level" and have an island to go up *to* by
    // definition, since they were performed on one.
    function dismissPanel() {
        if (!root.panelOpen)
            return;

        if (root.islandWasShown)
            root.closePanel();
        else
            // Closes the panel on its way through, via closeSurfaces()
            IslandService.hide();
    }

    // Clear everything except critical notifications; those stay until the
    // user deals with them individually.
    function clearAll() {
        const list = server.trackedNotifications.values
            .filter(n => n && n.urgency !== NotificationUrgency.Critical);
        for (let i = 0; i < list.length; i++)
            root.dismiss(list[i]);
    }

    // Close the notification centre without touching the tracked set, and
    // without the interact() that closePanel() does — the island calls this
    // from hide(), where an interact would immediately reopen it.
    //
    // Toasts are left alone on purpose: they are not an island surface, so
    // whether the island is open has nothing to do with whether a toast should
    // still be up. Clearing them here meant closing the island also silently
    // threw away notifications you had not read yet (DI-041).
    function closeSurfaces() {
        // Same as closePanel: toasts pending a clear outlive the centre
        toastClear.stop();
        root.panelOpen = false;
        root.syncVisibility();
    }

    function entryFor(n) {
        const ids = [];
        if (n.desktopEntry !== "") {
            ids.push(n.desktopEntry);
            if (!n.desktopEntry.endsWith(".desktop"))
                ids.push(n.desktopEntry + ".desktop");
        }

        const entries = DesktopEntries.applications.values;
        for (let i = 0; i < ids.length; i++) {
            const hit = entries.find(e => e.id === ids[i]);
            if (hit)
                return hit;
        }

        const name = n.appName.toLowerCase();
        if (name === "")
            return null;

        return entries.find(e =>
            e.name.toLowerCase() === name
            || e.startupClass.toLowerCase() === name) || null;
    }

    function windowFor(n, entry) {
        const keys = [];
        function add(value) {
            if (!value)
                return;
            const lower = String(value).toLowerCase();
            if (keys.indexOf(lower) === -1)
                keys.push(lower);
        }

        add(n.appName);
        add(n.desktopEntry);
        if (n.desktopEntry.endsWith(".desktop"))
            add(n.desktopEntry.slice(0, -".desktop".length));
        if (entry) {
            add(entry.id);
            add(entry.startupClass);
        }

        const windows = Hyprland.toplevels.values;

        for (let i = 0; i < windows.length; i++) {
            const win = windows[i];
            const ipc = win.lastIpcObject || {};
            const cls = String(ipc.class || "").toLowerCase();
            if (keys.indexOf(cls) !== -1)
                return win;
        }

        for (let i = 0; i < windows.length; i++) {
            const win = windows[i];
            const ipc = win.lastIpcObject || {};
            const title = String(ipc.title || "").toLowerCase();
            if (keys.some(k => k.length > 2 && title.indexOf(k) !== -1))
                return win;
        }

        return null;
    }

    // The notification's own primary action: the one its sender marked as
    // what clicking the notification should do.
    //
    // The spec gives that action the key `default` and says an implementation
    // is free not to *show* it — a click on the body is how it is meant to be
    // reached, which is why the action row filters it out rather than offering
    // a button that does what the whole card already does. Senders that do not
    // name one leave this null and clicking falls back to their window.
    function primaryAction(n) {
        if (!n)
            return null;

        const actions = n.actions || [];
        for (let i = 0; i < actions.length; i++) {
            const action = actions[i];
            if (action && String(action.identifier).toLowerCase() === "default")
                return action;
        }

        return null;
    }

    // What clicking a notification does: its primary action if it has one,
    // and otherwise the next most useful thing — focus the sender's window
    // when it is already running, or launch its desktop entry.
    function activate(n) {
        if (!n)
            return;

        const primary = root.primaryAction(n);
        if (primary) {
            // invoke() closes the notification too unless the sender marked
            // it resident, so there is nothing to dismiss here
            primary.invoke();
            return;
        }

        const entry = root.entryFor(n);
        const win = root.windowFor(n, entry);

        // Hyprland 0.56 evaluates a dispatch request as Lua, so the old
        // `focuswindow address:0x...` is a syntax error now rather than a
        // dispatch — measured, with the compositor answering
        //
        //   error: [string "return hl.dispatch(focuswindow address:0x...")]:1:
        //          ')' expected near 'address'
        //
        // every time a notification was clicked, which is to say this branch
        // silently did nothing at all. `focuswindow` is also gone from the
        // dispatcher table; focus takes a table now, and the window key wants
        // the same address string it always did (HyprlandToplevel.address has
        // no 0x prefix). Verified against a made-up address, which answers
        // "hl.focus: window not found" — i.e. the call itself is accepted.
        if (win) {
            Hyprland.dispatch(
                'hl.dsp.focus{ window = "address:0x' + win.address + '" }');
            return;
        }

        if (entry)
            entry.execute();
    }

    // Let a schedule or a keybind drive DND without going through the
    // island's toggle. ModeView watches the state, so any of these paths
    // produces the same schedule-started / schedule-ended alert.
    IpcHandler {
        target: "notifications"

        // quickshell ipc call notifications setDnd true
        function setDnd(on: bool): void {
            root.dnd = on;
        }

        function toggleDnd(): void {
            root.dnd = !root.dnd;
        }

        // quickshell ipc call notifications toggle
        function toggle(): void {
            root.togglePanel();
        }

        function open(): void {
            root.openPanel();
        }

        function close(): void {
            root.closePanel();
        }

        // What the centre's close button does, which is not the same thing as
        // `close` above: this one also takes the island with it when the
        // centre is the only reason it is up. Exposed because the button is
        // otherwise the only way to reach it, which would leave it
        // untestable from a script.
        function dismiss(): void {
            root.dismissPanel();
        }

        // TEMPORARY PROBE — remove
        function probeFocus(addr: string): void {
            Hyprland.dispatch(
                'hl.dsp.focus{ window = "address:0x' + addr + '" }');
        }

        // TEMPORARY PROBE — remove
        function probeActivate(app: string): string {
            const list = server.trackedNotifications.values;
            for (let i = 0; i < list.length; i++) {
                const n = list[i];
                if (!n || n.appName !== app)
                    continue;

                const all = (n.actions || []).map(a => a.identifier).join("|");
                const p = root.primaryAction(n);
                root.activate(n);
                return JSON.stringify({
                    actions: all,
                    primary: p ? p.identifier : null,
                    primaryText: p ? p.text : null
                });
            }
            return "not found";
        }

        function clearAll(): void {
            root.clearAll();
        }

        // Dismiss *everything*, critical notifications included.
        //
        // clearAll deliberately spares criticals so they cannot be swept away
        // by accident, which leaves no way to get back to an empty panel from
        // a script — the server is created with keepOnReload, so they also
        // survive a config reload, and a D-Bus CloseNotification on them is
        // not honoured. This is the escape hatch, used by
        // scripts/notify-demo.sh reset.
        function dismissAll(): void {
            const list = server.trackedNotifications.values.slice();
            for (let i = 0; i < list.length; i++)
                root.dismiss(list[i]);
        }

        // Tracked / grouped / toasting counts, so a script can tell what the
        // panel is actually holding without looking at the screen
        function count(): string {
            return JSON.stringify({
                tracked: root.count,
                groups: root.groups.length,
                toasts: root.toasts.length,
                critical: root.hasCritical,
                clearable: root.clearableCount,
                panelOpen: root.panelOpen,
                dnd: root.dnd
            });
        }
    }

    NotificationServer {
        id: server

        keepOnReload: true
        actionsSupported: true
        bodySupported: true
        imageSupported: true

        onNotification: n => {
            n.tracked = true;

            const next = Object.assign({}, root.arrivalTimes);
            next[n.id] = Date.now();
            root.arrivalTimes = next;
            root.notificationTick++;

            // Reloaded notifications are re-emitted by keepOnReload; they
            // belong in the panel but must not pop as brand-new toasts.
            if (!n.lastGeneration && root.shouldToast(n))
                root.addToast(n);
        }
    }

    Connections {
        target: server.trackedNotifications

        function onObjectRemovedPost(object) {
            root.removeToast(object);
        }
    }
}
