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

    readonly property alias model: stackModel

    ListModel { id: stackModel }

    // Alerts announce themselves here as they are instantiated: their key,
    // their own card view — which they render however they like — and
    // their priority. The service never sees a card's content; it only
    // manages which alerts show, in what order, for how long
    property var registry: ({})

    function register(key, view, priority) {
        registry[key] = { view: view, priority: priority ?? normal };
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
