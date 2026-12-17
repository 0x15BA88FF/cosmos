import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

// The clock panel: what the island morphs into when its clock is clicked.
//
// Eight views, one at a time — calendar, weather, pomodoro, timer, world
// clocks, alarms, tasks, notes — under a bar carrying the tab rail and the
// current page's actions. An overlay view like the launcher, an icon's menu and
// the control centre: out of the scroll cycle, entered deliberately, left
// through the island's back gesture.
//
// **Every view is exactly the same height** (`Config.clockPageHeight`), and that
// is the panel's one hard rule. The pill morphs once on the way in and once on
// the way out; changing views must never resize the island, so a view that
// wants more room than it has scrolls or elides inside itself (the alarms list
// and the notes grid do exactly that) rather than growing the panel.
//
// This file is the pager and the furniture. Each view is its own component and
// owns its own layout; the bar's two halves are ClockTabs and ClockBarActions.
// What is *running* in a view belongs to its services, because the panel is a
// view and a view can be unloaded (DI-016) — a pomodoro must not stop because
// the island hid.
//
// ---- why the dots became a rail -------------------------------------------
//
// There used to be a column of five-pixel dots on the trailing edge and nothing
// else: no bar, every page carrying its own header and its own controls, and
// Up/Down moving the pager.
//
// The dots were not the problem. **Up/Down was.** Paging on the arrow keys left
// nothing to walk a page's controls with, so the keyboard could reach the
// alarms page and then not a single alarm on it — and the same was true of the
// calendar's days, the timer's presets and the task list's rows. The control
// centre had already solved this one level over: tabs you can aim at, arrows
// that mean a direction on the surface. This is that, mirrored onto a panel
// whose pager runs vertically.
//
// Two things came with the rail that were not the point and are worth naming.
// Each page got its control row's worth of space back, because the actions
// moved up into the bar (the pomodoro and the timer are visibly roomier for
// it). And the primary action of every page now sits in the same place, which
// is a thing eight pages need and five could get away with not having.
Item {
    id: root

    // ---- metrics the slot publishes to the pill -------------------------
    readonly property real horizontalPadding: Config.clockPadding
    readonly property real verticalPadding: Config.clockPadding

    readonly property int page: ClockPanelService.page
    readonly property int pageCount: ClockPanelService.pageCount

    implicitWidth: Config.clockWidth
    implicitHeight: Config.clockPanelHeight

    width: root.implicitWidth
    height: root.implicitHeight

    // What the keyboard ring will find in here, as one value that changes
    // whenever the set does: the bar's tabs and actions, plus the page's own
    // controls.
    //
    // The pages are all in the scene at once (see the conveyor below), so the
    // *page* does not change what the ring can reach by being created —
    // `collectKeyboardItems` walks on `visible`, and only the current page is
    // visible. Paging is in here because that visibility is what the walk
    // reads, and the action cluster swaps on the same signal.
    //
    // Several other things change what is reachable *without* changing the
    // page, and all of them are in here. The four two-mode pages — the alarms
    // form, the notes editor, the world page's zone picker, the task field —
    // swap a page's contents in place. A task list with something done, and a
    // calendar looking at another month, each add a button to the bar. And the
    // lists' own lengths, the zone search's results among them: a note added
    // while you are looking at the grid is a new target, and the ring is walked
    // on this signal and no other.
    //
    // That last one was measured rather than reasoned about: a note written
    // through the IPC appeared in the grid and was *not* in the ring until the
    // page was changed and changed back. The counts are what fixed it.
    readonly property var ringContents: [
        root.page, ClockPanelService.pageName,
        ClockPanelService.alarmFormOpen, ClockPanelService.noteOpen,
        ClockPanelService.worldFormOpen, ClockPanelService.taskFormOpen,
        TasksService.doneCount > 0, ClockPanelService.monthOffset !== 0,
        TasksService.count, AlarmService.count, NotesService.count,
        WorldClockService.cities.length, worldPage.matches.length
    ]

    // Whether a text field inside the panel holds the keyboard. Forwarded to
    // the island, which counts it as the island itself holding the keyboard —
    // see IslandModule.keyboardActive for why that matters more than it looks.
    readonly property bool inputFocused:
        tasksPage.inputFocused || alarmsPage.inputFocused
        || notesPage.inputFocused || worldPage.inputFocused

    // Arrow keys mean directions on screen in here, not steps through the
    // order the controls happen to be written in — the calendar is a 7-column
    // grid and nothing else in the island is more obviously two-dimensional.
    // See IslandModule.moveSpatial.
    readonly property bool keyboardSpatial: true

    // ---- the bar ---------------------------------------------------------
    //
    // The tab rail on the left, the page's actions on the right, nothing in
    // between. No title, on the panel or on the pages: this surface is reached
    // by clicking the island and there is only one of it, the lit tab says
    // which page you are on, and three of the pages carried a heading that
    // repeated what was directly under it ("3 notes" above three notes). The
    // two that kept a first line keep it because it says something the content
    // cannot — the calendar's month, and the weather's place and the age of
    // its reading.
    Item {
        id: bar

        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right

        height: Config.clockBarHeight

        ClockTabs {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
        }

        ClockBarActions {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter

            alarmsPage: alarmsPage
            tasksPage: tasksPage
            notesPage: notesPage
            worldPage: worldPage
        }
    }

    // ---- the conveyor ----------------------------------------------------
    //
    // All eight views stacked vertically and slid as one strip, which is the
    // same mechanism the island's own view cycle uses one level up — and for
    // the same reason: the outgoing view leaves through one edge while the
    // incoming one arrives through the other, so a change reads as movement
    // along a line rather than as a cross-fade between unrelated things.
    //
    // **Vertically, under a horizontal rail** — which is the one place this
    // panel and the control centre disagree. That panel matches its slide to
    // its rail's axis, on the rule that an indicator laid out along one axis
    // cannot describe motion along the other. A rail of eight glyphs is not
    // laid out along an axis in that sense: it names the page rather than
    // reporting a position, so it has nothing to contradict. What is left to
    // match is the gesture, and the gesture that still pages this panel is the
    // wheel — which is vertical.
    //
    // Clipped to the panel, and every page is the panel's page height, so the
    // strip's position is the only thing that changes.
    Item {
        id: pager

        anchors.top: bar.bottom
        anchors.topMargin: Config.clockBarGap
        anchors.left: parent.left
        anchors.right: parent.right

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
            // pages that are off-screen made the Column stack the one that was
            // left at y 0, the strip's offset then pushed it out of the clip,
            // and the panel drew nothing at all from page two onward. Measured
            // through `islandDebug ring`, which reported the timer page's
            // controls at y −444. The emoji grid hit the same thing from the
            // other direction (see the refactor log): a fixed layout has nothing
            // to negotiate and cannot decline to run.
            //
            // Each page is `visible` only when it is the one showing — not
            // merely clipped. That is what keeps the keyboard ring on the view
            // the user is looking at (the walk reads `visible`, DI-008) and
            // keeps seven pages' worth of bindings idle while one is on screen.
            ClockCalendar {
                y: 0
                width: strip.width
                height: Config.clockPageHeight
                visible: root.pageShown(0)
            }

            ClockWeather {
                y: Config.clockPageHeight
                width: strip.width
                height: Config.clockPageHeight
                visible: root.pageShown(1)
            }

            ClockPomodoro {
                y: 2 * Config.clockPageHeight
                width: strip.width
                height: Config.clockPageHeight
                visible: root.pageShown(2)
            }

            ClockTimer {
                y: 3 * Config.clockPageHeight
                width: strip.width
                height: Config.clockPageHeight
                visible: root.pageShown(3)
            }

            ClockWorld {
                id: worldPage

                y: 4 * Config.clockPageHeight
                width: strip.width
                height: Config.clockPageHeight
                visible: root.pageShown(4)
            }

            ClockAlarms {
                id: alarmsPage

                y: 5 * Config.clockPageHeight
                width: strip.width
                height: Config.clockPageHeight
                visible: root.pageShown(5)
            }

            ClockTasks {
                id: tasksPage

                y: 6 * Config.clockPageHeight
                width: strip.width
                height: Config.clockPageHeight
                visible: root.pageShown(6)
            }

            ClockNotes {
                id: notesPage

                y: 7 * Config.clockPageHeight
                width: strip.width
                height: Config.clockPageHeight
                visible: root.pageShown(7)
            }
        }
    }

    // Whether a page is on screen: the current one, and every page while the
    // strip is mid-slide.
    //
    // All of them rather than the two the slide is actually between, because
    // the alternative reads `strip.y` — which changes every frame, so eight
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
    // **The wheel scrolls, and nothing else.** It used to page the panel, and
    // removing that is the second half of what the tab rail is for: paging on a
    // gesture made every list in here a trap, because a list that fit its page
    // handed the gesture back and the panel turned under the cursor instead.
    // Worse, the catcher was scoped to the pager, so a wheel over the bar or
    // the panel's own padding — a quarter of the surface — paged it with no
    // list involved at all. There are eight tabs you can aim at a pixel above
    // that; a gesture that moves between pages by accident is not worth having.
    //
    // So this fills the whole view and **consumes every wheel event**, whether
    // or not there was anything to scroll. That is deliberate: the island's own
    // handler sits below the pill and reads anything it is left as a view
    // cycle (DI-036). Cycling is inert while a surface owns the pill
    // (IslandService.cycle returns on morphOpen), so what it would actually do
    // is nothing — but "nothing, by luck, one level down" is not a contract.
    //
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

        onWheel: wheel => root.scrollList(wheel)
    }

    // Whichever Flickable the page on screen wants the wheel to move, or null.
    //
    // The page publishes it and the arithmetic lives here, which is the way
    // round that was wrong before: four pages each carried an identical
    // twenty-line `takeWheel` that differed only in which mode disabled it, so
    // a fix to the scrolling was four edits and a drift waiting to happen.
    readonly property var listFlick: {
        if (ClockPanelService.pageName === "tasks")
            return tasksPage.listFlick;
        if (ClockPanelService.pageName === "world")
            return worldPage.listFlick;
        if (ClockPanelService.pageName === "alarms")
            return alarmsPage.listFlick;
        if (ClockPanelService.pageName === "notes")
            return notesPage.listFlick;
        return null;
    }

    // Move that Flickable by the gesture, directly.
    //
    // `contentY` and not `flick()`, which is what this used to call and is why
    // a touchpad could not scroll these lists at all. `flick()` imparts a
    // *velocity*: a touchpad reports a few pixels per event, so `dy * 12` was
    // ~180px/s against a 4000px/s² deceleration — four pixels of travel per
    // event, which reads as a list that is stuck. Setting the position is 1:1
    // with the finger and exact at both ends.
    //
    // A wheel notch has no pixelDelta and reports 120 of angle, which would be
    // a 120px jump; halved, a notch is 60px — about two rows, which is what a
    // notch means everywhere else.
    function scrollList(wheel): bool {
        const list = root.listFlick;
        if (!list || list.contentHeight <= list.height)
            return false;

        const dy = wheel.pixelDelta.y !== 0
            ? wheel.pixelDelta.y : wheel.angleDelta.y / 2;

        if (dy === 0)
            return false;

        const limit = list.contentHeight - list.height;
        const next = Math.max(0, Math.min(list.contentY - dy, limit));

        if (next === list.contentY)
            return false;

        // Any flick still running would fight the assignment and win
        list.cancelFlick();
        list.contentY = next;
        return true;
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
