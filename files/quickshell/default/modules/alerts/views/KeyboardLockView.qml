import QtQuick
import QtQuick.Layouts

import "../../../config"
import "../../../services"
import "../../common"

// The keyboard-lock alert: the pill that pops when the caps lock / num
// lock state changes. Hyprland reports keyboard state through hyprctl
// devices, which has no event stream, so the KeyboardService polls it
Item {
    id: root

    readonly property bool capsLock: KeyboardService.capsLock
    readonly property bool numLock: KeyboardService.numLock

    // The last announced lock state; the first read seeds the baseline so
    // a shell that starts already toggled does not count as a change
    property string lastLock: ""
    property bool seeded: false

    function lockState() {
        return "Caps Lock " + (root.capsLock ? "On" : "Off") + " · Num Lock " + (root.numLock ? "On" : "Off");
    }

    // A lock toggle is an event: pushing the already-showing card revives
    // it in place with a fresh lifespan. Bursts of change signals (one key
    // press reported twice, a poll flicker) coalesce into a single push via
    // the debounce below, like the mic and volume OSDs
    function announce() {
        const state = root.lockState();

        if (!root.seeded) {
            root.seeded = true;
            root.lastLock = state;
            return;
        }

        if (root.lastLock === state)
            return;

        root.lastLock = state;
        AlertService.push("keyboard-lock");
    }

    Timer {
        id: announceTimer

        interval: 100
        repeat: false

        onTriggered: root.announce()
    }

    function requestAnnounce() {
        announceTimer.restart();
    }

    Connections {
        target: KeyboardService

        function onCapsLockChanged() { root.requestAnnounce(); }

        function onNumLockChanged() { root.requestAnnounce(); }
    }

    // The keyboard-lock alert's card content: a one-liner that fills the shared alert width
    Component {
        id: lockCard

        RowLayout {
            spacing: 8

            Icon {
                name: "lock"
                size: 16
                color: Config.amberColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Keyboard Lock"
                color: Config.foregroundColor
                font { bold: true; pixelSize: 13 }
                Layout.alignment: Qt.AlignVCenter
            }

            // The detail line takes whatever width is left and right-aligns
            // it, so the halves sit on opposite edges of the shared card width
            Text {
                text: root.lockState()
                color: Config.foregroundColor
                opacity: 0.45
                font.pixelSize: 13
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignRight
                verticalAlignment: Text.AlignVCenter
                Layout.fillWidth: true
            }
        }
    }

    Component.onCompleted:
        AlertService.register("keyboard-lock", lockCard, AlertService.low);
}
