pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import QtQuick

Singleton {
    id: root

    property bool dnd: false

    // How long the island peeks the default view when a notification
    // arrives, so its indicator is visible without pinning anything
    readonly property int peekDelay: 4500

    readonly property int count: server.trackedNotifications.values.length
    readonly property bool hasCritical: server.trackedNotifications.values.some(n => n.urgency === NotificationUrgency.Critical)

    // The raw server, for listeners that want to react to notifications
    // (its signals live here, not on the singleton root)
    readonly property alias server: server

    // Let a schedule or a keybind drive DND without going through the
    // island's toggle. ModeView watches the state, so any of these paths
    // produces the same schedule-started / schedule-ended alert
    IpcHandler {
        target: "notifications"

        // quickshell ipc call notifications setDnd true
        function setDnd(on: bool): void { root.dnd = on; }
        function toggleDnd(): void { root.dnd = !root.dnd; }
    }

    NotificationServer {
        id: server

        keepOnReload: true
        actionsSupported: true
        bodySupported: true
        imageSupported: true

        onNotification: n => {
            n.tracked = true;

            // Peek the default view, where the notification indicator lives,
            // so the island shows it without pinning; the island hides
            // again when the peek ends. The notification card itself is
            // pushed by the Notification alert in modules/alerts
            if (!root.dnd || n.urgency === NotificationUrgency.Critical)
                IslandService.peek("default", root.peekDelay);
        }
    }
}
