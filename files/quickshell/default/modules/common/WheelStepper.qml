import QtQuick

import "../../config"

// Turns wheel events into discrete steps, so one touchpad swipe is a few
// steps rather than a hundred.
//
// Every scroller in the island that moves by whole units — a page of the
// control centre's grid, a row of a device list or an icon's menu, the
// launcher's selection, one notch of a slider — used to act once per wheel
// event. That is exactly right for a wheel, where one event *is* one notch,
// and completely wrong for a touchpad: the compositor reports
// high-resolution scrolling as a stream of small `pixelDelta`s, dozens of
// them for one finger movement, so a single swipe ran the whole list or
// paged the grid to its far end. The island's view cycle was the only
// scroller that did not behave that way, because it coalesces a gesture into
// one action (see IslandService.cycleScroll).
//
// This measures travel instead of counting events. Deltas accumulate, a step
// is emitted each time the accumulation crosses one step's worth, and what
// the gesture ends on is rounded (see the settle Timer) — so a long swipe
// gives several steps, a flick gives one, and a wheel notch still gives
// exactly one step the instant it arrives. It is a step *rate* rather than a
// debounce: every step but a flick's is emitted while the fingers are still
// moving, so scrolling stays immediate.
//
// Usage: declare it inside the wheel `MouseArea` and hand it the event.
//
//     MouseArea {
//         acceptedButtons: Qt.NoButton
//         property bool keyboardSkip: true
//
//         onWheel: wheel => stepper.take(wheel)
//
//         WheelStepper {
//             id: stepper
//             onStepped: direction => list.scrollBy(direction)
//         }
//     }
Item {
    id: root

    // Pixels of high-resolution travel one step costs. A page-sized move
    // passes Config.scrollPageStepPixels instead.
    property real stepPixels: Config.scrollStepPixels

    // Whether a sideways swipe counts. On for a surface that moves
    // horizontally (the control centre's pages run sideways, and a two-finger
    // horizontal swipe is the gesture that most looks like it should do
    // that); off for a vertical list, where a horizontal swipe means
    // nothing and must not move the selection.
    property bool horizontal: false

    // One step, in the direction scrolled: +1 forward (scrolling down, or
    // right), -1 back. The direction is already in the sign the compositor
    // reports, which has each device's natural-scroll setting applied to it
    // (see Config.scrollInvertCycle) — so handlers need no correction.
    signal stepped(int direction)

    // Travel since the last step was emitted, in the units of whichever
    // device is scrolling. Readable for debugging; not something to set.
    property real travel: 0

    // What one step cost the last time an event arrived, so the gesture's
    // leftover travel can be rounded against the unit it was measured in
    // (a notch is 120; a touchpad's step is `stepPixels`).
    property real unit: 0

    // A wheel notch, in the angle units QWheelEvent reports. A touchpad
    // reports fractions of one and fills in pixelDelta as well, which is how
    // the two devices are told apart — QML's WheelEvent does not expose the
    // device itself.
    readonly property int notch: 120

    // This is not a visual item and must never be walked by the keyboard
    // ring: `collectKeyboardItems` recurses through children looking for
    // anything carrying `clicked`, and it skips what is not visible. The
    // Timer below is a plain QObject and runs regardless.
    visible: false

    // Fold a wheel event into steps, emitting `stepped` once per step's
    // worth of travel. Returns the number of steps emitted, which is 0 for
    // a delta too small to have crossed one yet.
    function take(wheel): int {
        // Which axis first. Vertical wins when both move, which is what a
        // diagonal swipe on a touchpad mostly is. Qt reports a positive x for
        // scrolling *left*, so both axes already carry the same sign for
        // "forward" and one accumulator can hold either.
        //
        // Then which field, and this is the part to get right: a touchpad
        // populates `pixelDelta` and may leave `angleDelta` at zero, while a
        // wheel reports whole 120-unit notches in `angleDelta` and no pixels
        // (measured on this machine — `islandDebug geom`'s `.scroll.lastWheel`
        // is how to re-measure it, and QML's WheelEvent does not expose the
        // device, so the fields are the only discriminator there is). Reading
        // only `angleDelta` is how a touchpad ends up feeling unresponsive
        // against a wheel; this is the same precedence the island's own cycle
        // uses.
        //
        // The *unit* then has to come from the same field as the delta, or the
        // arithmetic is in two currencies at once: 120 of angle is one notch,
        // and 120 pixels is a good inch of finger travel.
        const pixels = wheel.pixelDelta.y !== 0
            || (root.horizontal && wheel.pixelDelta.x !== 0);

        const delta = pixels
            ? (wheel.pixelDelta.y !== 0 ? wheel.pixelDelta.y : wheel.pixelDelta.x)
            : (wheel.angleDelta.y !== 0 ? wheel.angleDelta.y
               : (root.horizontal ? wheel.angleDelta.x : 0));

        if (delta === 0)
            return 0;

        // One notch is one step by definition, so a wheel is unchanged by all
        // of this: 120 of angle against a 120 step emits immediately and
        // leaves nothing behind. A high-resolution wheel — fractions of a
        // notch, still no pixels — accumulates those fractions until they make
        // a notch, which is the same rule and not a special case.
        const unit = pixels ? Math.max(1, root.stepPixels) : root.notch;
        root.unit = unit;

        // Reversing mid-gesture discards what was accumulated the other way.
        // Carrying it would make the first step back come late by however
        // far the fingers had already travelled forward.
        if (root.travel !== 0 && (root.travel > 0) !== (delta > 0))
            root.travel = 0;

        root.travel += delta;
        settle.restart();

        let steps = 0;
        while (Math.abs(root.travel) >= unit) {
            const direction = root.travel < 0 ? 1 : -1;
            root.travel -= root.travel < 0 ? -unit : unit;
            root.stepped(direction);
            steps++;

            // A handler is free to tear down the surface this stepper lives
            // in (a step that closes a menu, say), and continuing to emit
            // into it would be emitting into a destroyed object.
            if (!root.parent)
                break;
        }

        return steps;
    }

    // The gesture is over. Round what it ended on rather than carrying it or
    // dropping it: past half a step it becomes one more step, below that it
    // is forgotten.
    //
    // Which is what makes a *flick* work. Accumulated travel alone means a
    // gesture shorter than one step does nothing whatsoever, and a flick is
    // exactly that — the smallest deliberate scroll there is, and the one a
    // notch answers immediately on a wheel. Rounding it up gives the touchpad
    // the same answer. Carrying it instead would make the next swipe step
    // early, which reads as the scroll being inconsistent.
    Timer {
        id: settle

        interval: Config.scrollSettleDelay
        repeat: false

        onTriggered: {
            const travel = root.travel;
            root.travel = 0;

            if (root.unit <= 0 || Math.abs(travel) * 2 < root.unit)
                return;

            root.stepped(travel < 0 ? 1 : -1);
        }
    }
}
