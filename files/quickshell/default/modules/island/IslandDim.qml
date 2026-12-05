import Quickshell
import Quickshell.Wayland
import QtQuick

import "../../services"
import "../../config"

// Dims everything behind the island while the island holds the keyboard.
//
// The dim means exactly one thing: **your keystrokes go to the island**. It
// follows observed focus, not a mode flag, so it cannot appear over an island
// that does not actually have the keyboard — which is how typing used to leak
// into the app behind while the screen looked modal.
//
// So a hover-opened island never dims (the keyboard still belongs to whatever
// you are working in), and it starts dimming the moment you click it or open
// it with Super+I.
//
// Sits one layer below the island (Overlay) and catches clicks on the empty
// backdrop, which is where the island's pointer navigation lives: left click
// to close, right click to go back.
PanelWindow {
    id: dim

    // The backdrop fades in and out; the surface stays mapped through the
    // fade-out so the window does not disappear before its opacity reaches 0
    // Tied to `committed`, i.e. the island having been deliberately opened —
    // not to observed keyboard focus.
    //
    // Focus was the honest signal while a hover-opened island could exist
    // without it, but it is not a *stable* one: it can drop and return for a
    // frame around a view change, which made the backdrop visibly blink when a
    // workspace switch peeked a view underneath an open island. `committed` is
    // state this shell owns and only changes when the user asks it to.
    //
    // It is still honest, because committing is now only reachable by clicking
    // the island or pressing Super+I — both of which hand over the keyboard.
    // criticalOpen is the exception: it commits automatically without a click
    // and so never holds focus, which is exactly why it must not dim.
    readonly property bool active:
        IslandService.committed && !IslandService.criticalOpen
    property bool dimShown: false

    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    visible: dimShown

    // Only the active pin catches input; during the fade-out the surface is
    // still mapped for rendering but clicks pass through to the windows below
    mask: dim.active ? activeMask : emptyMask

    Region {
        id: activeMask
        Region { item: backdrop }
    }

    Region { id: emptyMask }

    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "cosmos-island-dim"

    onActiveChanged: {
        if (active) {
            hideTimer.stop();
            dimShown = true;
        } else {
            hideTimer.restart();
        }
    }

    Timer {
        id: hideTimer

        interval: Config.animationDuration + 20
        repeat: false

        onTriggered: {
            if (!dim.active)
                dim.dimShown = false;
        }
    }

    // The backdrop itself only fades; its click area closes and goes back
    Rectangle {
        id: backdrop

        anchors.fill: parent
        // Fade the backdrop in and out; it never morphs in size
        opacity: dim.active ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Config.animationDuration; easing.type: Config.easingStandard } }
        color: Qt.rgba(0, 0, 0, 0.35)

        // The backdrop is the island's back gesture for the pointer, and the
        // mouse's counterpart to the two keys: left click is Escape, right
        // click is Backspace.
        //
        // Left click closes outright, however deep you are. Backing out of a
        // launcher you typed four modes into would otherwise take four clicks
        // to leave, and "I am done with this" deserves one gesture.
        //
        // Right click goes back one level — out of a launcher mode, out of an
        // actions submenu, out of the notification centre — and closes the
        // island only once there is nothing behind it, exactly as
        // IslandService.back() defines that for every surface. It is the same
        // call Backspace makes, so the pointer and the keyboard cannot drift
        // apart.
        //
        // Why the backdrop, and why *only* the backdrop: it is the one target
        // that exists for every surface, costs no space in a pill that has
        // little, and is always in the same place — so back does not move
        // around or vanish depending on what the island morphed into. It is
        // also the one target you cannot hit by accident, which the pill's own
        // empty space could not claim: the padding ring and the gap beside a
        // short row sit a few pixels from the thing you were aiming at, and
        // the launcher's background is part of the field you are typing into.
        // Both briefly carried these gestures; neither does now.
        MouseArea {
            anchors.fill: parent
            enabled: dim.active
            acceptedButtons: Qt.LeftButton | Qt.RightButton

            onClicked: mouse => {
                if (mouse.button === Qt.LeftButton) {
                    IslandService.hide();
                    return;
                }

                if (!IslandService.back())
                    IslandService.hide();
            }
        }
    }
}
