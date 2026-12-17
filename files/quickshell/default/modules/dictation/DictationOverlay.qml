import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick

import "../../config"
import "../../services"

// The dictation surface: a glow at the cursor and a card beside it, over
// everything.
//
// **One window, and not a Variants over the screens. That is load-bearing.**
//
// It was `Variants { model: Quickshell.screens }` with `screen: modelData`,
// one surface per output, and the surface that produced **received no pointer
// events at all** — no hover, no clicks, nothing, while rendering perfectly.
// That is what made the card unclickable, and it cost two wrong diagnoses
// (first the input region, then the compositor) before it was bisected: a
// plain PanelWindow hovers, the same window mapped late by a dynamic
// `visible` still hovers, and only the Variants-wrapped one goes deaf.
// Assigning `screen` appears to re-create the surface without its input
// region.
//
// So: one window, no `screen` assignment, like every other module in this
// shell — Wallpaper, FrameModule, IslandModule and IslandDim are all single
// PanelWindows. The cost is that the overlay lives on one output; a cursor on
// another monitor gets the card clamped to this one's edge. That is the same
// limitation the rest of the shell already has, and it is worth far less than
// a surface you can click.
//
// **This window takes the pointer while it is up.** It used to be masked down
// to the card's rectangle so the rest of the desktop stayed clickable. That is
// the better design and it is not what is here: while the Variants bug was
// unknown the mask was the obvious suspect and was removed to rule it out.
// With the real cause found the mask can come back — see the input section
// below, it is one line. Until then the backdrop makes the capture harmless:
// click off the card and the overlay dismisses.
//
// The keyboard is never asked for (`keyboardFocus: None`). It cannot be: the
// window the transcript is going into has to keep focus, or `wtype` types
// into this surface instead of into it.
PanelWindow {
    id: overlay

    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"

    // Over fullscreen windows too. Dictation is modeless and you start it
    // while looking at something else; a surface that hid behind the thing you
    // were dictating into would be useless in the one case it is most wanted.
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

    // ---- following the cursor ---------------------------------------------
    //
    // The window covers the screen and takes the pointer, so it is told where
    // the pointer is — every motion event, at the rate the pointer actually
    // moves. That is the position the aura and the card follow.
    //
    // This replaces polling `hyprctl cursorpos` on a 20Hz timer, which is what
    // this did before the mask came off and the only thing available then.
    // Thirty subprocesses a second produced a position that was already stale
    // when it arrived and moved in visible steps between readings. Motion
    // events cost nothing and are frame-accurate.
    //
    // A HoverHandler, not the backdrop MouseArea: a MouseArea stops updating
    // `mouseX`/`mouseY` the moment a child takes the hover, so the aura would
    // freeze exactly when the pointer moved onto the card. Hover propagates up
    // to ancestors, and a HoverHandler on the window's own content item is an
    // ancestor of everything here, so it keeps seeing the pointer wherever it
    // is.
    //
    // `hyprctl` is still what places the aura for the *first* frame, before
    // any motion has happened — see DictationService.cursorX. After that this
    // takes over and the poll stops.
    HoverHandler {
        id: pointer

        onPointChanged: {
            if (pointer.hovered)
                DictationService.pointerLive = true;
        }
    }

    readonly property bool pointerTracked: pointer.hovered
        && DictationService.pointerLive

    // Window coordinates for the aura and the card. The fallback origin is the
    // monitor's, because `hyprctl cursorpos` answers in Hyprland's global
    // layout coordinates while this window's are the output's.
    readonly property real cursorLocalX: overlay.pointerTracked
        ? pointer.point.position.x
        : (DictationService.cursorKnown
            ? DictationService.cursorX - overlay.originX
            : overlay.width / 2)
    readonly property real cursorLocalY: overlay.pointerTracked
        ? pointer.point.position.y
        : (DictationService.cursorKnown
            ? DictationService.cursorY - overlay.originY
            : overlay.height / 2)

    // Only mapped while there is something to show, and only on the screen
    // the cursor is on. An overlay left mapped would keep a transparent
    // layer surface on every output for the whole session.
    // There is one window, so there is no "is the cursor on this screen?" to
    // ask any more — a session means the surface is wanted. That test used to
    // exist to keep one output's surface from appearing on all of them, and it
    // went with the Variants it belonged to.
    readonly property bool wanted: DictationService.active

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

    // ---- the input region ------------------------------------------------
    //
    // **There is no mask: the whole window takes the pointer while it is up.**
    //
    // It should be `mask: Region { item: card }` — one line, written below —
    // so that only the card is clickable and the rest of the desktop carries
    // on as normal. Two things stand between here and there.
    //
    // The first is fixed: the window was wrapped in Variants and received no
    // pointer events at all, masked or not (see the note at the top of the
    // file). That was the actual cause of a card nobody could click, and
    // every earlier theory about the region was chasing it.
    //
    // The second is that the mask cannot be verified from here. A nested
    // compositor delivers no button events at all (its seat reports zero
    // capabilities), and hover — the only pointer signal that does arrive —
    // comes from a virtual pointer that is destroyed as soon as the command
    // creating it exits, so enter/leave on a 364px target is not a
    // measurement to trust. A full-screen input region is the one shape that
    // needs no measuring.
    //
    // So this ships hijacking the pointer, deliberately and at the user's
    // request, because a surface you can click beats a polite one you cannot.
    // The backdrop keeps that honest: click anywhere off the card and the
    // overlay dismisses, so the pointer is never held with no way out.
    //
    // To restore the polite version once a click can be tested on real
    // hardware, this is the whole change:
    //
    //     mask: Region { item: card }
    //
    // `item`, never a hand-rolled x/y/width/height — the island says why at
    // its own mask: a rect binding only commits a new native input region
    // when Quickshell notices the Region's own properties change, and that
    // path does not fire reliably on every frame, so the region lags the item
    // it describes. The first attempt here was a rect *and* gated on
    // `presence > 0.5`, which mapped the window with a 0x0 region and grew
    // one only after the fade. Both halves of the same mistake.

    // Everything that is not the card. Outside the input region, so it is
    // only reached when something has gone wrong with the mask — but if the
    // pointer does land here, dismissing is the right thing, and it keeps a
    // full-screen capture from ever being a trap.
    MouseArea {
        id: backdrop

        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

        // Tracked so `dictationDebug` can report where the pointer is in
        // this window own coordinates. "The card is not reacting" and
        // "this window is being sent nothing" look identical from outside
        // and need completely different fixes.
        hoverEnabled: true

        // Counted alongside the card's own, so `dictationDebug` can tell
        // "the compositor sends this window nothing" from "the clicks are
        // arriving and missing the card"
        property int clicks: 0

        onClicked: {
            backdrop.clicks++;
            DictationService.dismiss();
        }
    }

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
    IpcHandler {
        target: "dictationDebug"

        function state(): string {
            return JSON.stringify({
                screen: overlay.screen ? overlay.screen.name : null,
                monitorKnown: overlay.monitorKnown,
                monitorScale: overlay.monitorScale,
                origin: [overlay.originX, overlay.originY],
                wanted: overlay.wanted,
                visible: overlay.visible,
                presence: Math.round(overlay.presence * 100) / 100,
                window: [overlay.width, overlay.height],

                // Is the surface being given pointer events at all? This
                // is the first fork when the card does nothing: no hover
                // and no clicks means the compositor is not routing to
                // this window, and nothing in the QML can be at fault.
                cardHovered: card.hovered,
                windowHovered: pointer.hovered,
                pointerLive: DictationService.pointerLive,
                pointerAt: [Math.round(overlay.cursorLocalX),
                            Math.round(overlay.cursorLocalY)],
                cardClicks: card.clickCount,
                backdropClicks: backdrop.clicks,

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
