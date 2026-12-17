import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick

import "../../config"
import "../../services"

// The dictation surface: a glow at the cursor and a card beside it, over
// everything, taking no input except on the card itself.
//
// **The point of this file is the mask.** A full-screen layer surface that
// accepted input would swallow every click on the desktop for as long as it
// was up — you could not keep working while dictating, and the click that
// pastes would land on the overlay instead of telling you where it went. So
// the window is mapped over the whole screen and its input region is set to
// exactly one rectangle: the card. The aura, which is the large and obvious
// part, is not in the region at all — it can sit directly over a button and
// the button still takes the click. Same arrangement FrameModule uses for the
// screen border, with a hole in it instead of nothing.
//
// The keyboard is never asked for either (`keyboardFocus: None`). It cannot
// be: the window the transcript is going into has to stay focused, or `wtype`
// types into the overlay's own surface. That is also why there is no Escape
// key here — the keybind that started the session is what ends it, and the
// card has a discard button for the mouse.
//
// One window per screen. The cursor is in Hyprland's global layout
// coordinates, so each window subtracts its own monitor's origin and shows
// nothing unless the cursor is on it.
Variants {
    model: Quickshell.screens

    PanelWindow {
        id: overlay

        required property var modelData

        screen: overlay.modelData

        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"

        // Over fullscreen windows too. Dictation is modeless and you start it
        // while looking at something else; a surface that hid behind the thing
        // you were dictating into would be useless in the one case it is most
        // wanted.
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.namespace: "cosmos-dictation"

        // Takes no space from tiled windows — it is over them, not beside them
        exclusionMode: ExclusionMode.Ignore

        // ---- where the cursor is, in this window's coordinates ------------
        //
        // The test is against the *monitor's* geometry, never this window's.
        //
        // It was the window's, and that could not work: `visible` depends on
        // this, and an unmapped window is 0x0 — so the bounds test compared the
        // cursor against an empty rectangle, said no, and the window stayed
        // unmapped forever. The overlay never appeared once, on any screen, and
        // logged nothing at all while doing it. A window's own size is not
        // available to the expression that decides whether to show the window.
        //
        // Hyprland's monitor geometry is also the right frame of reference on
        // its own merits: `hyprctl cursorpos` answers in layout coordinates, and
        // so do `monitor.x` and `monitor.y`. The one conversion needed is the
        // size, which Hyprland reports as the mode's pixels — layout coordinates
        // are those divided by the monitor's scale.

        readonly property var monitor: Hyprland.monitorFor(overlay.screen)

        // Whether that monitor actually told us anything.
        //
        // Not a null check, and this is the second time the same trap caught
        // this file. `Hyprland.monitorFor()` answers with an *object* either
        // way: measured on a compositor that is not Hyprland, it returns a
        // monitor whose x, width and height are all 0 rather than null. Every
        // null and truthiness test passes, the bounds test below then compares
        // the cursor against a 0x0 rectangle, and the overlay stays unmapped
        // forever without logging a thing.
        //
        // It is not only the no-Hyprland case either: the same stub is what
        // there is before Hyprland has answered, so a keybind pressed early in
        // a real session would land on it too.
        readonly property bool monitorKnown: !!overlay.monitor
            && overlay.monitor.width > 0 && overlay.monitor.height > 0

        readonly property real monitorScale: overlay.monitorKnown
            && overlay.monitor.scale > 0 ? overlay.monitor.scale : 1

        readonly property int originX: overlay.monitorKnown ? overlay.monitor.x : 0
        readonly property int originY: overlay.monitorKnown ? overlay.monitor.y : 0

        readonly property bool cursorHere: {
            if (overlay.monitorKnown) {
                if (!DictationService.cursorKnown)
                    return overlay.monitor === Hyprland.focusedMonitor;

                const lx = DictationService.cursorX - overlay.originX;
                const ly = DictationService.cursorY - overlay.originY;
                return lx >= 0 && ly >= 0
                    && lx < overlay.monitor.width / overlay.monitorScale
                    && ly < overlay.monitor.height / overlay.monitorScale;
            }

            // Not Hyprland, or Hyprland has not answered yet. One screen gets
            // the surface — the first — rather than none of them: a dictation
            // session with no visible surface anywhere is worse than one on the
            // wrong output, and is what a nested test session would otherwise
            // look like.
            return Quickshell.screens.length > 0
                && overlay.screen === Quickshell.screens[0];
        }

        // Window coordinates for the aura and the card. Safe to measure the
        // window here — by the time anything reads these the window is mapped,
        // because `cursorHere` above is what mapped it.
        readonly property real cursorLocalX: DictationService.cursorKnown
            ? DictationService.cursorX - overlay.originX
            : overlay.width / 2
        readonly property real cursorLocalY: DictationService.cursorKnown
            ? DictationService.cursorY - overlay.originY
            : overlay.height / 2

        // Only mapped while there is something to show, and only on the screen
        // the cursor is on. An overlay left mapped would keep a transparent
        // layer surface on every output for the whole session.
        readonly property bool wanted: DictationService.active && overlay.cursorHere

        visible: overlay.wanted || overlay.presence > 0.001

        // One number the aura and the card both fade and lift off, animated
        // once here rather than twice in them
        property real presence: 0

        Behavior on presence {
            NumberAnimation {
                duration: Config.durationStandard
                easing.type: Config.easingStandard
            }
        }

        onWantedChanged: overlay.presence = overlay.wanted ? 1 : 0
        Component.onCompleted: overlay.presence = overlay.wanted ? 1 : 0

        // ---- the input region ---------------------------------------------
        //
        // The card, and nothing else. Everything outside this passes clicks
        // through to whatever is underneath, which is the whole reason this
        // window can cover the screen.
        //
        // `item` rather than an explicit rect. It was a rect, gated on
        // `presence > 0.5` so that a half-faded card could not own input —
        // which meant the window was *mapped with a 0x0 input region* and only
        // grew one a frame later, once the fade had passed halfway. That is a
        // region the surface has to be told about after the fact, and it left
        // the card unclickable: no paste, and the buttons that used to be on
        // it could not be pressed either. Tracking the item is the form
        // Quickshell maintains itself, and the region is right on the first
        // frame rather than after an animation.
        //
        // The card being clickable during its own fade-out is the trade, and
        // it is the right way round: a click landing on a card that is on its
        // way out does what the card said it would do.
        mask: Region { item: card }

        // ---- debug ----------------------------------------------------------
        //
        // `quickshell -c default ipc call dictationDebug state`.
        //
        // Read-only, and it exists because this surface decides whether to
        // exist at all out of three things it cannot show you — the monitor
        // Hyprland reports, the cursor bounds test, and the input region — and
        // when that decision comes out wrong the symptom is an overlay that
        // never appears and logs nothing. Both bugs found while building this
        // (the window measuring itself to decide whether to map, and
        // `monitorFor()` answering with a zero-sized stub) were invisible from
        // the outside and obvious from one call to this. Same reasoning as
        // modules/island/IslandDebug.qml, which exists for the same reason.
        //
        // One window per screen, but IPC targets are global: without the guard
        // a second monitor would try to register the same name and one of them
        // would lose. The first screen is the one that answers.
        IpcHandler {
            target: "dictationDebug"
            enabled: overlay.screen === Quickshell.screens[0]

            function state(): string {
                return JSON.stringify({
                    screen: overlay.screen ? overlay.screen.name : null,
                    monitorKnown: overlay.monitorKnown,
                    monitorScale: overlay.monitorScale,
                    origin: [overlay.originX, overlay.originY],
                    cursorHere: overlay.cursorHere,
                    wanted: overlay.wanted,
                    visible: overlay.visible,
                    presence: Math.round(overlay.presence * 100) / 100,
                    window: [overlay.width, overlay.height],

                    // Is the surface being given pointer events at all? This
                    // is the first fork when the card does nothing: no hover
                    // and no clicks means the compositor is not routing to
                    // this window, and nothing in the QML can be at fault.
                    hovered: card.hovered,
                    clicks: card.clickCount,

                    card: [card.x, card.y, card.width, card.height],
                    aura: [aura.x, aura.y, aura.width, aura.height],
                    auraVisible: aura.visible,
                    auraWeight: Math.round(aura.weight * 100) / 100
                }, null, 2);
            }
        }

        // ---- the aura -------------------------------------------------------
        //
        // Centred on the cursor. The position is eased rather than set: the
        // cursor is polled (DictationService.cursorInterval, 20Hz) and jumping
        // to each reading would be visibly steppy, while a short ease between
        // them reads as the glow following the pointer.
        CursorAura {
            id: aura

            x: overlay.cursorLocalX - width / 2
            y: overlay.cursorLocalY - height / 2

            presence: overlay.presence
            level: DictationService.level
            live: DictationService.listening

            Behavior on x {
                NumberAnimation {
                    duration: 90
                    easing.type: Easing.OutCubic
                }
            }
            Behavior on y {
                NumberAnimation {
                    duration: 90
                    easing.type: Easing.OutCubic
                }
            }
        }

        // ---- the card -------------------------------------------------------
        //
        // Down and to the right of the cursor by default, which is where a
        // pointer is least likely to be heading next. Flipped to the other side
        // of the cursor when there is no room, and clamped to the screen after
        // that — a card half off the edge would take half its clicks and show
        // half its transcript.
        //
        // Declared after the aura, so it draws over it: the bloom bleeds out
        // from under the card's edges, which is what makes the two read as one
        // object instead of a glow and a separate popup.
        DictationCard {
            id: card

            readonly property int gap: 74
            // Not Config.outerGap (8px). That is the gap the shell's own panels
            // keep from the edge, and this card is a floating thing over other
            // people's windows — at 8px it reads as stuck to the edge rather
            // than hovering near it.
            readonly property int margin: 16

            x: {
                const right = overlay.cursorLocalX + gap;
                const left = overlay.cursorLocalX - gap - width;
                const fits = right + width <= overlay.width - margin;
                return Math.max(margin, Math.min(
                    fits ? right : Math.max(margin, left),
                    overlay.width - width - margin));
            }

            y: {
                const below = overlay.cursorLocalY + 44;
                const above = overlay.cursorLocalY - 44 - height;
                const fits = below + height <= overlay.height - margin;
                return Math.max(margin, Math.min(
                    fits ? below : Math.max(margin, above),
                    overlay.height - height - margin));
            }

            presence: overlay.presence

            // Same ease as the aura, so the pair travel together. Without it
            // the card would teleport between cursor readings while the glow
            // glided, and they would stop looking attached.
            Behavior on x {
                NumberAnimation {
                    duration: 90
                    easing.type: Easing.OutCubic
                }
            }
            Behavior on y {
                NumberAnimation {
                    duration: 90
                    easing.type: Easing.OutCubic
                }
            }
        }
    }
}
