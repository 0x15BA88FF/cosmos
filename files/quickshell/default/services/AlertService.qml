pragma Singleton

import Quickshell
import QtQuick

Singleton {
    id: root

    // Priority levels, most important first. The stack is always sorted by
    // priority: a card is inserted above every card of its own or lower
    // priority, so a critical alert preempts whatever is showing and pushes
    // the rest down
    readonly property int critical: 0
    readonly property int normal: 1
    readonly property int low: 2

    // Default lifespans per priority; low-priority cards are OSD-like and
    // brief, critical ones linger
    readonly property int criticalTimeout: 7000
    readonly property int normalTimeout: 4000
    readonly property int lowTimeout: 2500

    // How many cards may stack at once; pushing past this closes the
    // lowest-priority, oldest one
    readonly property int maxCards: 4

    // When true, pushes are ignored. Used to suppress alerts during startup
    // while initial device/service state settles
    property bool startupSuppressed: false

    // How long a suppression lasts past the gesture that asked for it.
    //
    // A control writes the new level out to the device, and the OSD watching
    // that device only learns of it when the change comes back as a property
    // change — which it then coalesces over a 100ms breath before pushing.
    // So the window has to outlive the round trip *and* that breath, or the
    // echo of a drag's last step pops the card the gesture meant to silence
    readonly property int suppressWindow: 600

    readonly property alias model: stackModel

    ListModel { id: stackModel }

    // Alerts announce themselves here as they are instantiated: their key,
    // their own card view — which they render however they like — and
    // their priority. The service never sees a card's content; it only
    // manages which alerts show, in what order, for how long
    property var registry: ({})

    // Deadlines, in epoch ms, for the keys whose OSD is currently held
    // quiet.
    //
    // A change the user made from the shell's own UI — dragging a control
    // centre slider, clicking the mute beside it — is already shown by the
    // control that made it, and the OSDs watch their device rather than the
    // keybind that moved it, so without this they pop a second copy of a
    // fact the open panel is stating already. Nothing suppresses on behalf
    // of a keybind or a script, which is what leaves those popping as before
    property var suppressedUntil: ({})

    function register(key, view, priority) {
        registry[key] = { view: view, priority: priority ?? normal };
    }

    // Hold `key`'s OSD quiet for one suppression window. Meant to be called
    // per step of a gesture rather than once around it: every call pushes
    // the deadline out, so a drag of any length stays covered without the
    // caller having to pair up a press and a release
    function suppress(key) {
        if (registry[key] === undefined)
            console.warn("AlertService: suppressing unregistered alert '" + key + "'");

        suppressedUntil[key] = Date.now() + suppressWindow;
    }

    function suppressed(key) {
        const until = suppressedUntil[key];
        return until !== undefined && Date.now() < until;
    }

    function timeoutFor(priority) {
        return priority === critical ? criticalTimeout
             : priority === low ? lowTimeout
             : normalTimeout;
    }

    // Show a registered alert. Pushing an already-showing key revives it in
    // place (refreshing its lifespan) instead of stacking a duplicate —
    // e.g. an OSD that keeps refreshing
    function push(key) {
        if (startupSuppressed)
            return;

        // Dropped, not deferred: the card would be reporting a level the
        // user is already watching move, and arriving late with it is worse
        // than not arriving. This also declines to revive a card already on
        // the stack, so an OSD a keybind put up plays out its own lifespan
        // instead of being held open by a gesture that wants it gone
        if (suppressed(key))
            return;

        const def = registry[key];
        if (def === undefined) {
            console.warn("AlertService: pushing unregistered alert '" + key + "'");
            return;
        }

        const at = indexOf(key);
        if (at !== -1) {
            stackModel.setProperty(at, "closing", false);
            stackModel.setProperty(at, "revision", stackModel.get(at).revision + 1);
            return;
        }

        // Insert above the first card of equal or lower importance so
        // newer cards also lead within their own priority
        let insertAt = stackModel.count;
        for (let i = 0; i < stackModel.count; i++) {
            if (stackModel.get(i).priority >= def.priority) {
                insertAt = i;
                break;
            }
        }

        stackModel.insert(insertAt, {
            key: key,
            view: def.view,
            priority: def.priority,
            timeout: timeoutFor(def.priority),
            revision: 0,
            closing: false,
        });

        if (stackModel.count > maxCards)
            beginClose(stackModel.get(stackModel.count - 1).key);
    }

    // Start the close animation for a card; the card removes itself from
    // the model once the animation has played
    function beginClose(key) {
        const at = indexOf(key);
        if (at !== -1)
            stackModel.setProperty(at, "closing", true);
    }

    function remove(key) {
        const at = indexOf(key);
        if (at !== -1)
            stackModel.remove(at);
    }

    // Close everything on the stack, playing each card out
    function clear() {
        for (let i = 0; i < stackModel.count; i++)
            beginClose(stackModel.get(i).key);
    }

    function indexOf(key) {
        for (let i = 0; i < stackModel.count; i++)
            if (stackModel.get(i).key === key)
                return i;
        return -1;
    }
}
