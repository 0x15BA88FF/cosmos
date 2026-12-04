pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Placeholder state for laptops with a touchscreen: screen input (touch
// reaching the screen) and the touchpad itself. A device service owns the
// real state later; the island's video submenu toggles read and write
// these until then
Singleton {
    id: root

    // Whether touch input is allowed onto the screen
    property bool screenInput: false

    // Whether the touchpad stays on
    property bool touchpad: true

    IpcHandler {
        target: "input-devices"

        // quickshell ipc call input-devices setScreenInput false
        function setScreenInput(on: bool): void { root.screenInput = on; }

        // quickshell ipc call input-devices setTouchpad true
        function setTouchpad(on: bool): void { root.touchpad = on; }
    }
}
