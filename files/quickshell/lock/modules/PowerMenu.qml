import Quickshell
import QtQuick

import "../config"

// The power button, and the actions behind it.
//
// A lock screen has to offer these. The machine it is holding shut may want
// shutting down by someone who cannot unlock it — the lid is closed, the train
// is arriving — and the alternative is holding the hardware button, which is
// the one way of turning this machine off that no filesystem gets a say in.
// Every login window on every platform makes the same call.
//
// Two steps rather than one, and that is the whole of the confirmation: the
// island spells its destructive actions press-and-hold, which is right for a
// row of actions reachable in one click from a launcher, and overkill for a
// menu that already took a click to open. There is no dialog.
Item {
    id: root

    property bool open: false

    implicitWidth: Theme.barHeight
    implicitHeight: Theme.barHeight

    // `execDetached` and not a `Process`: the command outlives this process on
    // purpose. `systemctl poweroff` returns once logind has accepted the job,
    // but the lock is being torn down by that same shutdown — a child waited on
    // by a dying parent is a job that may never get sent.
    function run(command) {
        root.open = false;
        Quickshell.execDetached(["systemctl", command]);
    }

    BarMenu {
        id: menu

        open: root.open
        minWidth: root.implicitWidth

        // Listed in the island's own order (ActionsCatalog's `power` group),
        // least destructive first, so the same four actions are in the same
        // sequence wherever they are reached from. It does put "Shut down"
        // nearest the button — the price of reading top to bottom in a menu
        // that opens upward, and the reason the menu is a second click rather
        // than a hover.
        BarMenuRow {
            width: menu.rowWidth

            icon: "moon"
            label: "Suspend"

            onTriggered: root.run("suspend")
        }

        // Honest caveat, same as the island's: this machine's only swap is
        // zram (modules/power.nix) and hibernation needs somewhere persistent
        // to write the image, so systemd will refuse. Offered anyway rather
        // than dimmed, because the answer belongs to the host's disk layout
        // and not to the lock screen.
        BarMenuRow {
            width: menu.rowWidth

            icon: "monitor-pause"
            label: "Hibernate"

            onTriggered: root.run("hibernate")
        }

        BarMenuRow {
            width: menu.rowWidth

            icon: "rotate-ccw"
            label: "Restart"

            onTriggered: root.run("reboot")
        }

        BarMenuRow {
            width: menu.rowWidth

            icon: "power"
            label: "Shut down"

            onTriggered: root.run("poweroff")
        }
    }

    BarPill {
        id: pill

        anchors.fill: parent

        interactive: true
        active: root.open

        // A circle and not a capsule with a word in it. The glyph is universal
        // enough not to need the label, and the three pills to its left are all
        // text — a fourth would make the bar a sentence with a button on the
        // end instead of a row with an action on it.
        inset: 0

        onClicked: root.open = !root.open

        Icon {
            anchors.verticalCenter: parent.verticalCenter

            name: "power"
            color: pill.hovered || root.open ? Theme.foreground : Theme.mutedForeground
        }
    }
}
