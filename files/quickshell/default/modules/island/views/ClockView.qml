// The dot Repeater's delegate reads `root` from this file. Bound makes that
// capture explicit and checked at compile time rather than resolved through the
// creation context at runtime, which is the mechanism behind the standing
// delegate warnings elsewhere (DI-021). It declares its `index` required.
pragma ComponentBehavior: Bound

import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

// The clock panel: what the island morphs into when its clock is clicked.
//
// Five views, one at a time — calendar, pomodoro, timer, world clocks, alarms —
// with a slim column of dots on the trailing edge saying which. An overlay view
// like the launcher, an icon's menu and the control centre: out of the scroll
// cycle, entered deliberately, left through the island's back gesture.
//
// **Every view is exactly the same height** (`Config.clockPageHeight`), and that
// is the panel's one hard rule. The pill morphs once on the way in and once on
// the way out; a scroll between views must never resize the island, so a view
// that wants more room than it has scrolls or elides inside itself (the alarms
// list does exactly that) rather than growing the panel.
//
// This file is the pager and nothing else. Each view is its own component and
// owns its own layout; what is *running* in them belongs to their services,
// because the panel is a view and a view can be unloaded (DI-016) — a pomodoro
// must not stop because the island hid.
Item {
    id: root

    // ---- metrics the slot publishes to the pill -------------------------
    readonly property real horizontalPadding: Config.clockPadding
    readonly property real verticalPadding: Config.clockPadding

    readonly property int page: ClockPanelService.page
    readonly property int pageCount: ClockPanelService.pageCount

    implicitWidth: Config.clockWidth
    implicitHeight: Config.clockPageHeight

    width: root.implicitWidth
    height: root.implicitHeight

    // What the keyboard ring will find in here, as one value that changes
    // whenever the set does: the page's own controls, plus the dots.
    //
    // The pages are all in the scene at once (see the conveyor below), so the
    // *page* does not change what the ring can reach — `collectKeyboardItems`
    // walks on `visible`, and only the current page is visible. Paging is in
    // here anyway, because that visibility is what the walk reads and it
    // changes with the page rather than with anything being created.
    readonly property var ringContents: [root.page, ClockPanelService.pageName]

    // Whether a text field inside the panel holds the keyboard. Forwarded to
    // the island, which counts it as the island itself holding the keyboard —
    // see IslandModule.keyboardActive for why that matters more than it looks.
    readonly property bool inputFocused:
        tasksPage.inputFocused || alarmsPage.inputFocused

    // Arrow keys mean directions on screen in here, not steps through the
    // order the controls happen to be written in — the calendar is a 7-column
    // grid and nothing else in the island is more obviously two-dimensional.
    // See IslandModule.moveSpatial.
    readonly property bool keyboardSpatial: true

    // ---- the conveyor ----------------------------------------------------
    //
    // All five views stacked vertically and slid as one strip, which is the
    // same mechanism the island's own view cycle uses one level up — and for
    // the same reason: the outgoing view leaves through one edge while the
    // incoming one arrives through the other, so a scroll reads as movement
    // along a line rather than as a cross-fade between unrelated things.
    //
    // Clipped to the panel, and every page is the panel's own height, so the
    // strip's position is the only thing that changes.
    Item {
        id: pager

        anchors.top: parent.top
        anchors.left: parent.left

        width: Config.clockPageWidth
        height: Config.clockPageHeight
        clip: true

        Item {
            id: strip

            width: pager.width
            height: Config.clockPageHeight * ClockPanelService.pageCount

            // One page height per view, and the strip is taller than the
            // panel: the pager's clip is what makes only one show.
            y: -root.page * Config.clockPageHeight

            Behavior on y {
                NumberAnimation {
                    id: slide

                    duration: Config.durationStandard
                    easing.type: Config.easingStandard
                }
            }

            // Placed by arithmetic in a plain Item, *not* stacked by a Column.
            //
            // A positioner skips children that are not visible — so hiding the
            // four pages that are off-screen made the Column stack the one that
            // was left at y 0, the strip's offset then pushed it out of the
            // clip, and the panel drew nothing at all from page two onward.
            // Measured through `islandDebug ring`, which reported the timer
            // page's controls at y −444. The emoji grid hit the same thing from
            // the other direction (see the refactor log): a fixed layout has
            // nothing to negotiate and cannot decline to run.
            //
            // Each page is `visible` only when it is the one showing — not
            // merely clipped. That is what keeps the keyboard ring on the view
            // the user is looking at (the walk reads `visible`, DI-008) and
            // keeps four pages' worth of bindings idle while one is on screen.
            ClockCalendar {
                y: 0
                width: strip.width
                height: Config.clockPageHeight
                visible: root.pageShown(0)
            }

            ClockPomodoro {
                y: Config.clockPageHeight
                width: strip.width
                height: Config.clockPageHeight
                visible: root.pageShown(1)
            }

            ClockTimer {
                y: 2 * Config.clockPageHeight
                width: strip.width
                height: Config.clockPageHeight
                visible: root.pageShown(2)
            }

            ClockWorld {
                id: worldPage

                y: 3 * Config.clockPageHeight
                width: strip.width
                height: Config.clockPageHeight
                visible: root.pageShown(3)
            }

            ClockAlarms {
                id: alarmsPage

                y: 4 * Config.clockPageHeight
                width: strip.width
                height: Config.clockPageHeight
                visible: root.pageShown(4)
            }

            ClockTasks {
                id: tasksPage

                y: 5 * Config.clockPageHeight
                width: strip.width
                height: Config.clockPageHeight
                visible: root.pageShown(5)
            }
        }
    }

    // Whether a page is on screen: the current one, and every page while the
    // strip is mid-slide.
    //
    // All of them rather than the two the slide is actually between, because
    // the alternative reads `strip.y` — which changes every frame, so five
    // `visible` bindings would re-evaluate per frame for the length of the
    // slide. The pager clips, so a page that is shown but off the strip's
    // window draws nothing. Same trade the control centre's grid makes while
    // it pages.
    readonly property bool sliding: slide.running

    function pageShown(index: int): bool {
        return root.sliding || index === root.page;
    }

    // ---- the wheel -------------------------------------------------------
    //
    // One view per gesture, anywhere on the panel.
    //
    // `WheelStepper` at the page-sized threshold is what makes that true on a
    // touchpad: a swipe is dozens of small pixel deltas, and acting per event
    // would run the whole pager in one flick (see Config.scrollPageStepPixels).
    // A wheel notch is one unit by definition, so a mouse moves one view per
    // notch.
    //
    // It also has to *consume* the wheel: the island's own handler sits below
    // the pill and reads anything it is left as a view cycle, which would
    // scroll the island's views out from under the panel (DI-036).
    // `Qt.NoButton` keeps this to the wheel, so the controls above it still
    // get their clicks.
    MouseArea {
        anchors.fill: parent

        acceptedButtons: Qt.NoButton

        // It carries `clicked` like any MouseArea, so without this the ring
        // would collect it as one target the size of the whole panel — the
        // icon menu's wheel catcher and the control grid's opt out the same
        // way. `enabled: false` would not be enough: the ring walks on
        // `visible` (DI-008).
        property bool keyboardSkip: true

        onWheel: wheel => {
            // A page with a list of its own takes the wheel while that list has
            // somewhere to go, and hands it back at either end. Asked *before*
            // the stepper, so a gesture spent scrolling a list is not also
            // accumulated into a page turn.
            if (root.listScroll !== null && root.listScroll.takeWheel(wheel))
                return;

            stepper.take(wheel);
        }

        WheelStepper {
            id: stepper

            stepPixels: Config.scrollPageStepPixels

            onStepped: direction => {
                IslandService.interact();
                ClockPanelService.cyclePage(direction);
            }
        }
    }

    // Whichever page on screen has a list of its own, or null. The page
    // publishes a `takeWheel(wheel)` and the handler above asks it first — so
    // the pager knows nothing about lists, and a page with one does not have to
    // reimplement paging to keep its own scrolling.
    readonly property var listScroll: {
        if (ClockPanelService.pageName === "tasks")
            return tasksPage;
        if (ClockPanelService.pageName === "world")
            return worldPage;
        if (ClockPanelService.pageName === "alarms")
            return alarmsPage;
        return null;
    }

    // ---- the dots --------------------------------------------------------
    //
    // A column on the trailing edge: one per view, the current one drawn as a
    // capsule rather than a larger circle — a dot that grows moves its
    // neighbours, and one that lengthens does not.
    //
    // Clickable, unlike the control centre's page dots: five views is a set you
    // aim at, where that grid's dots are a position readout for a scroll. The
    // hit target is `clockDotHitSize` square around a 5px dot, because the dot
    // is what you see and not what you have to hit.
    Column {
        id: dots

        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter

        spacing: Config.clockDotSpacing

        Repeater {
            model: root.pageCount

            Item {
                id: dot

                required property int index

                readonly property bool current: dot.index === root.page

                width: Config.clockDotHitSize
                height: Config.clockDotSize

                // The corner the ring should trace: the dot's own, not a
                // capsule guessed from the hit area's proportions (see
                // IslandModule.selectionRing)
                readonly property real keyboardRadius: Config.clockDotSize / 2

                Rectangle {
                    anchors.centerIn: parent

                    width: Config.clockDotSize
                    height: dot.current
                        ? Config.clockDotActiveLength : Config.clockDotSize
                    radius: width / 2

                    color: dot.current
                        ? Config.foregroundColor
                        : Qt.alpha(Config.foregroundColor, 0.3)

                    Behavior on height {
                        NumberAnimation {
                            duration: Config.durationQuick
                            easing.type: Config.easingStandard
                        }
                    }

                    Behavior on color {
                        ColorAnimation {
                            duration: Config.durationQuick
                            easing.type: Config.easingStandard
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent

                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor

                    // Takes no argument: the keyboard ring activates a
                    // MouseArea target by calling clicked(null), and a dot
                    // does the same thing whichever input reached it
                    onClicked: {
                        IslandService.interact();
                        ClockPanelService.setPage(dot.index);
                    }
                }
            }
        }
    }

    // Clicks on the panel's own background are content, not empty island
    // space: without this they fall through to the island's handler below the
    // pill, which dismisses the island (DI-036). The same guard StatusView,
    // LauncherView, MenuView and ControlView use, and like the launcher's it
    // swallows the click and does nothing with it — a near-miss beside a
    // control must not throw the panel away.
    TapHandler {
        gesturePolicy: TapHandler.ReleaseWithinBounds

        onTapped: IslandService.interact()
    }
}
