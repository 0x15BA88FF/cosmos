import QtQuick

import "../actions"
import "../../../config"
import "../../../services"

// The island's actions view: one row of whatever the action catalogue says
// belongs at the level currently open.
//
// This file used to be 674 lines — seven hand-written `Row`s, one per submenu,
// each gated on a `visible:` binding, all of them permanently in the scene, and
// a width that was a seven-way conditional over their names. It is a renderer
// now, in the same sense WorkspacesView already was: ActionsCatalog says what
// the actions are, ActionsService says which of them are on screen, and this
// draws them.
//
// What that bought, beyond the line count:
//
//  - Submenus nest. "capture" → "video" was two *siblings* in a flat namespace
//    with a hardcoded parent map to get back out; now it is a path.
//  - Only the open level is in the scene. The other six rows are not built,
//    rather than built and hidden — which is the invariant R-A1 is about, one
//    level down.
//  - `IslandService.interact()` happens in one place (ActionsService.activate)
//    instead of in every handler, where leaving it out was a silent bug.
Item {
    id: root

    // Everything in the row is a 24px circle, so the view is one of them tall.
    readonly property int size: 24

    implicitWidth: content.width
    implicitHeight: root.size

    // The row is clipped to the animating width, so the outgoing level is cut
    // off rather than crushed while the pill resizes around it.
    clip: true

    Item {
        id: content

        width: row.implicitWidth
        height: root.size

        // Animated here, as it always has been, because a submenu change is a
        // change of content inside one view rather than a change of view: the
        // panel is not transitioning, so there is no transition for it to take
        // its target from (R-C2).
        Behavior on width {
            NumberAnimation { duration: Config.durationSmooth; easing.type: Config.easingStandard }
        }

        ActionRow {
            id: row

            anchors.verticalCenter: parent.verticalCenter
            actions: ActionsService.rows
        }
    }
}
