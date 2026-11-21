pragma Singleton

import Quickshell
import QtQuick

Singleton {
    id: root

    property date now: new Date()

    Timer {
        // The clock is only rendered to the minute, so no need to tick
        // every second
        interval: 5000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.now = new Date()
    }
}
