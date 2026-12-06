import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

// One slider in the control centre: a bare pill with its icon inside the knob.
//
// No label, no percentage and no card. The icon says which slider this is and
// the fill says where it is, so a readout beside a filled bar would be the
// same fact written twice. The pill *is* the control — there is no container
// around it, because the panel is the only surface in the control centre.
//
// This owns no value. `value` is bound to the service by whoever instantiates
// it and every gesture here calls out, so the system stays the single source
// of truth: a keybind, another application or wpctl moving the level moves
// this slider, because there is no local copy for the two to disagree about.
Item {
    id: root

    // Where the control is now, 0..1, as read from the system
    property real value: 0

    // Icon drawn inside the knob. A caller that wants it to change with the
    // level (the volume slider's speaker) binds an expression here.
    property string icon: ""

    // Dim the whole slider: the mute toggles beside the volume and microphone
    // sliders do this, so "this control is not doing anything right now" is
    // visible without taking the control away.
    property bool dimmed: false

    // Whether the slider can be driven at all.
    //
    // False means the device cannot report or accept a level — a virtual node
    // standing in as the default, say — and then the control genuinely does
    // nothing, so it must not *feel* like it does. A control that takes a
    // grab, shrinks under the press and moves nothing is worse than one that
    // plainly does not respond.
    //
    // Distinct from `dimmed`: a muted sink is dimmed but entirely adjustable,
    // because a muted device's level is still a real setting. These are two
    // different facts and the view sets them separately.
    property bool interactive: true

    // Whether this slider has a device list to offer on a right click.
    // Brightness does not, so a right click there must do nothing rather than
    // open an empty list.
    property bool hasMenu: false

    // Set while this slider's device list is expanded, so the knob can show
    // that the surface below belongs to it
    property bool menuOpen: false

    // The value changed and should be written to the system. Emitted on every
    // step of a drag, not on release: the control centre writes through.
    signal moved(real value)

    // A right click, for a slider that has a device list
    signal menuRequested()

    implicitWidth: 100
    implicitHeight: Config.controlSliderHeight

    opacity: root.dimmed ? 0.45 : 1

    Behavior on opacity {
        NumberAnimation { duration: Config.durationQuick; easing.type: Config.easingStandard }
    }

    // ---- the value <-> position mapping ---------------------------------
    //
    // The knob has width, so the distance it can actually travel is the track
    // minus the knob — not the track. Mapping against the full width instead
    // is the bug that makes a slider unable to reach either end: 0% would
    // leave the knob half off the left edge (so it clamps, and the first few
    // percent of travel do nothing), and 100% would need the knob's centre at
    // the right edge, which it can never reach.
    //
    // So position is measured in knob *left edges* over the usable track, and
    // 0 and 1 land exactly at the two ends by construction.
    readonly property real knobSize: Config.controlKnobSize
    readonly property real usableTrack:
        Math.max(0, root.width - Config.controlKnobInset * 2 - root.knobSize)

    readonly property real clamped: Math.max(0, Math.min(1, root.value))

    // Where the knob's left edge sits, in this item's coordinates
    readonly property real knobX:
        Config.controlKnobInset + root.clamped * root.usableTrack

    // Turn a press/drag x into a value. The grab point is the knob's centre,
    // so the knob lands under the cursor rather than beside it.
    function valueAt(x: real): real {
        if (root.usableTrack <= 0)
            return 0;

        const left = x - Config.controlKnobInset - root.knobSize / 2;
        return Math.max(0, Math.min(1, left / root.usableTrack));
    }

    function apply(x: real): void {
        root.moved(root.valueAt(x));
    }

    // Nudge by one step. Shared by the wheel and the arrow keys so the two
    // cannot drift apart on what a step is.
    function step(direction: int): void {
        const next = root.clamped + direction * Config.controlStep;
        root.moved(Math.max(0, Math.min(1, next)));
    }

    // ---- the pill --------------------------------------------------------

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: Qt.alpha(Config.foregroundColor, 0.15)
    }

    // The fill. Its right edge is the knob's right edge, never less, so the
    // knob always sits *on* the filled part and the icon inside it is always
    // over fill rather than over empty track — which is what keeps a white
    // glyph legible at 0% as well as at 100%.
    Rectangle {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter

        width: root.knobX + root.knobSize + Config.controlKnobInset
        height: parent.height
        radius: height / 2
        color: Qt.alpha(Config.foregroundColor, 0.32)

        // No Behavior on width: the fill tracks the knob, and the knob tracks
        // the cursor. Easing it would make a drag feel like it was catching
        // up with the finger. External changes animate because `value` itself
        // arrives in steps the service publishes.
    }

    // The knob: a position for the icon, and nothing else.
    //
    // It deliberately has no fill. A distinct white disc read as a separate
    // object sitting on the track — the one piece of the panel that was a
    // *thing* rather than a surface — and the fill already says where the
    // value is, so the disc was saying it twice in a louder voice. Tinting it
    // to match the fill instead of removing it does not work either: both are
    // translucent, so the overlap would double the alpha and the knob would
    // come back as a brighter circle.
    //
    // So the icon rides the leading edge of the fill, and the fill is the only
    // thing marking the position.
    Item {
        id: knob

        x: root.knobX
        anchors.verticalCenter: parent.verticalCenter

        width: root.knobSize
        height: root.knobSize

        // Grows a touch while the slider is being driven or has its device
        // list open, so the control says which pill the surface below belongs
        // to without needing a line drawn between them. With no disc to grow
        // it is the icon that does, which is the only thing left to give
        // press feedback with.
        scale: area.pressed ? 1.08 : root.menuOpen ? 1.04 : 1

        Behavior on scale {
            NumberAnimation { duration: Config.durationInstant; easing.type: Config.easingStandard }
        }

        // A Loader rather than a `visible:`-gated Icon: bindings evaluate
        // whether or not the item is visible, and Icon resolves its SVG path
        // from `name` — so an empty name would read `icons/.svg` and log a
        // failure. Same reasoning as MenuView's row icons.
        Loader {
            anchors.centerIn: parent

            active: root.icon !== ""

            sourceComponent: Component {
                Icon {
                    // Foreground, not background: the icon now sits on the
                    // track fill rather than on a white disc, so it is the
                    // light mark on a dark surface and not the reverse
                    name: root.icon
                    size: Config.controlKnobIconSize
                    color: Config.foregroundColor
                }
            }
        }
    }

    // ---- input -----------------------------------------------------------
    //
    // One MouseArea over the whole pill: a click anywhere on it sets the
    // value, and a press becomes a drag. Declared last so it is above the
    // knob, which is why pressing the knob and pressing the track are the
    // same gesture.
    MouseArea {
        id: area

        anchors.fill: parent

        // A slider that cannot be driven takes no input at all — no grab, no
        // press feedback, no device list, and no place in the keyboard ring.
        //
        // `visible` and not `enabled`: a disabled MouseArea is not reliably
        // out of the input path, because Qt's effective-enable propagation
        // early-returns on a subtree that already matches the new value
        // (DI-008, agent guide §6 pitfall 1). `visible: false` is the only
        // thing that removes it, and it is also what the ring walks on, so
        // this takes the slider out of both with one property.
        visible: root.interactive

        hoverEnabled: false
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton

        // The drag continues outside the pill's bounds: a slider this short is
        // easy to leave by a few pixels while pulling it to one end, and a
        // gesture that stopped there would strand the value mid-travel. The
        // grab is what delivers the moves once the cursor is outside.
        preventStealing: true

        // The ring traces the pill's own corner rather than guessing a capsule
        // from its proportions — see IslandModule.selectionRing. It happens to
        // *be* a capsule, so this agrees with the guess; it is declared so it
        // stays right if the pill's corner ever stops being half its height.
        property real keyboardRadius: root.height / 2

        // Arrow keys reach this slider through here: declaring the function is
        // what tells IslandModule the control is continuous, and it then
        // routes the arrows to the value instead of to the ring — but only
        // once Enter has stepped *into* the slider, because a control that
        // claimed all four arrows on selection left no key to leave it with
        // (IslandModule.adjustSelection). Named for the gesture rather than
        // for the key, because the wheel performs the same one.
        function keyboardAdjust(direction) {
            root.step(direction);
        }

        // Shift+Enter is right click's keyboard parity throughout the island
        // (IslandModule.secondaryAction calls this), so it opens the device
        // list exactly as the right button does — one gesture, two inputs.
        signal rightClicked()

        onRightClicked: {
            if (root.hasMenu)
                root.menuRequested();
        }

        // A MouseArea carries `clicked` by construction, which is what makes
        // this a keyboard-ring target (see IslandModule.collectKeyboardItems).
        //
        // The ring activates a target by calling clicked(null), and Enter on a
        // slider must not jump the value to wherever the pointer happens to be
        // sitting — so the null case is ignored on purpose. That is also what
        // made Enter free to mean "step into this control" instead: it did
        // nothing here, and adjusting is the arrow keys' job via
        // keyboardAdjust above.
        onClicked: mouse => {
            if (!mouse)
                return;

            if (mouse.button === Qt.RightButton && root.hasMenu)
                root.menuRequested();
        }

        onPressed: mouse => {
            if (mouse.button !== Qt.LeftButton)
                return;

            IslandService.interact();
            root.apply(mouse.x);
        }

        onPositionChanged: mouse => {
            if (!area.pressed || !(mouse.buttons & Qt.LeftButton))
                return;

            root.apply(mouse.x);
        }

        // One step per notch, or per `scrollStepPixels` of touchpad travel.
        // A step is 5% (Config.controlStep), so stepping once per wheel
        // *event* took a touchpad swipe from silent to full and back — the
        // level is a continuous value, but the wheel moves it in units and a
        // unit has to cost the same gesture on both devices.
        //
        // Consumed deliberately, and it has to be: the island's own wheel
        // handler sits below the pill and reads anything it is left as a view
        // cycle (DI-036). `take()` consumes the event whether or not it
        // completed a step, which is what keeps a slow swipe over a slider
        // from cycling the island's views.
        onWheel: wheel => stepper.take(wheel)

        WheelStepper {
            id: stepper

            // Up is more, matching the arrow keys: `step` takes +1 for more
            // and the scroll direction reports +1 for *down*.
            onStepped: direction => {
                IslandService.interact();
                root.step(-direction);
            }
        }
    }
}
