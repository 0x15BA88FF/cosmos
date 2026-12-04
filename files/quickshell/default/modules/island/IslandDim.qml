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
// backdrop so they dismiss it.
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

    // The backdrop itself only fades; its click area dismisses the pin
    Rectangle {
        id: backdrop

        anchors.fill: parent
        // Fade the backdrop in and out; it never morphs in size
        opacity: dim.active ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Config.animationDuration; easing.type: Config.easingStandard } }
        color: Qt.rgba(0, 0, 0, 0.35)

        // Clicking the backdrop dismisses the island
        MouseArea {
            anchors.fill: parent
            enabled: dim.active
            onClicked: IslandService.hide()
        }
    }
}
