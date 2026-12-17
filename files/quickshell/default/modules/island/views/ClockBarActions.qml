import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

// The clock panel's action cluster: what the page you are looking at is *for*,
// pinned to the right of the bar opposite the tab rail.
//
// The pages used to carry these themselves — the calendar's month chevrons in
// its own header, the timer's play button in a row across the bottom, the
// alarms page's plus beside its "Next:" line — and the cost of that was paid
// three times over. Each page spent a row of its 228px on furniture, the
// primary control sat somewhere different on every page, and the pager's own
// gesture (Up/Down) had to be the thing that moved between them, which is what
// left the arrow keys with nothing to reach a control with.
//
// So the furniture is one row and the pages are all content. A cluster is at
// most three 24px buttons, which is what `Config.clockBarHeight` leaves beside
// eight tabs, and the primary action of each page is the one drawn *filled* —
// the same inversion a lit tile uses, so "the button you came here to press" is
// identifiable without reading a glyph.
//
// One cluster per page, all of them in the scene and only one `visible`: that
// is what the keyboard ring walks (DI-008), and it is why swapping clusters
// costs nothing. The clusters are *here* rather than in the pages because they
// are the bar's layout, not the page's — but the gestures that need a page's
// own state (seeding an alarm draft, opening the task field or the zone
// picker, taking the keyboard for a new note) call into the page, which is what
// the four item properties below are for.
Item {
    id: root

    // The pages that own a gesture this bar fires. Passed in by ClockView,
    // which has them all in the scene anyway, rather than looked up by name:
    // a declared property fails at compile time where a string lookup would
    // fail silently at 2am.
    property Item alarmsPage: null
    property Item tasksPage: null
    property Item notesPage: null
    property Item worldPage: null

    readonly property string page: ClockPanelService.pageName

    // The note the editor is on, or null for the grid. Read once here and
    // handed to the cluster below, so the colour and delete buttons cannot
    // disagree about which note they are acting on.
    readonly property int noteId: ClockPanelService.noteOpen
    readonly property var note: root.noteId > 0
        ? NotesService.note(root.noteId) : null

    // The cluster on screen decides the width, and the bar anchors this to its
    // right edge — so the rail never has to know how wide the actions are.
    implicitWidth: calendar.visible ? calendar.implicitWidth
        : weather.visible ? weather.implicitWidth
        : pomodoro.visible ? pomodoro.implicitWidth
        : timer.visible ? timer.implicitWidth
        : world.visible ? world.implicitWidth
        : alarms.visible ? alarms.implicitWidth
        : tasks.visible ? tasks.implicitWidth
        : notes.visible ? notes.implicitWidth : 0

    implicitHeight: Config.clockBarHeight

    width: root.implicitWidth
    height: root.implicitHeight

    // ---- the spin ----------------------------------------------------------
    //
    // One rotation, shared by every action in this bar that goes and *asks*
    // something: the weather's refresh and the world clocks' re-resolve. Both
    // spawn a process and both take long enough that "did I press it" is a real
    // question, and neither has anything else to say until the answer lands —
    // the numbers under them either change or they do not.
    //
    // Plain state that the buttons bind to, rather than a RotationAnimation on
    // each glyph: IconButton already puts a `Behavior on rotation` there, and an
    // animation writing the same property would be fighting it (DI-004 in
    // miniature — a value that is animated must not also be an input).
    //
    // One animation for both because only one can be running: the two buttons
    // are on different pages.
    QtObject {
        id: spin

        property real angle: 0
    }

    readonly property bool working:
        (weather.visible && WeatherService.loading)
        || (world.visible && WorldClockService.resolving)

    NumberAnimation {
        target: spin
        property: "angle"
        from: 0
        to: 360
        duration: 900
        loops: Animation.Infinite
        running: root.working
        onStopped: spin.angle = 0
    }

    // ---- the calendar ------------------------------------------------------
    //
    // Back a month, forward a month, and a way home. "Home" is only there once
    // you have left — the month is an offset from today, so at zero the button
    // would be a control that does nothing, and a button that sometimes does
    // nothing is one you stop trusting.
    Row {
        id: calendar

        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter

        visible: root.page === "calendar"
        spacing: Config.clockBarActionGap

        IconButton {
            width: Config.clockBarButtonSize
            height: Config.clockBarButtonSize

            icon: "tray-chevron"
            iconSize: Config.clockBarGlyphSize
            hoverColor: Qt.alpha(Config.foregroundColor, 0.26)

            onClicked: {
                IslandService.interact();
                ClockPanelService.stepMonth(-1);
            }

            Tooltip { text: "Previous month" }
        }

        IconButton {
            width: Config.clockBarButtonSize
            height: Config.clockBarButtonSize

            visible: ClockPanelService.monthOffset !== 0
            icon: "calendar-dot"
            iconSize: Config.clockBarGlyphSize
            buttonColor: Qt.alpha(Config.foregroundColor, 0.85)
            iconColor: Config.backgroundColor
            hoverColor: Config.foregroundColor

            onClicked: {
                IslandService.interact();
                ClockPanelService.showMonth(0);
            }

            Tooltip { text: "Back to this month" }
        }

        IconButton {
            width: Config.clockBarButtonSize
            height: Config.clockBarButtonSize

            icon: "tray-chevron"
            iconSize: Config.clockBarGlyphSize
            iconRotation: 180
            hoverColor: Qt.alpha(Config.foregroundColor, 0.26)

            onClicked: {
                IslandService.interact();
                ClockPanelService.stepMonth(1);
            }

            Tooltip { text: "Next month" }
        }
    }

    // ---- the weather -------------------------------------------------------
    //
    // One button, and it spins while the fetch is out. That is the whole
    // feedback a refresh gets: the numbers under it either change or they do
    // not, and fifteen minutes is long enough that "did I press it" is a real
    // question.
    Row {
        id: weather

        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter

        visible: root.page === "weather"
        spacing: Config.clockBarActionGap

        IconButton {
            id: weatherRefresh

            width: Config.clockBarButtonSize
            height: Config.clockBarButtonSize

            icon: "refresh-cw"
            iconSize: Config.clockBarGlyphSize

            // Filled while the reading is stale, because then refreshing *is*
            // the primary action on this page — the numbers below are the last
            // thing the network said rather than the weather.
            buttonColor: WeatherService.stale
                ? Qt.alpha(Config.amberColor, 0.5)
                : Qt.alpha(Config.foregroundColor, 0.15)
            hoverColor: Qt.alpha(Config.foregroundColor, 0.3)

            // The glyph turns rather than the button, so the circle stays put
            // and the press scale still reads. Driven off `loading`, which is
            // the Process's own `running` — nothing here guesses at a duration.
            iconRotation: spin.angle

            onClicked: {
                IslandService.interact();
                WeatherService.refresh();
            }

            Tooltip {
                text: WeatherService.loading
                    ? "Refreshing…"
                    : "Refresh · last checked " + WeatherService.ageWord
            }
        }

    }

    // ---- the pomodoro ------------------------------------------------------
    //
    // Reset, the phase control, skip. The same three the page used to carry at
    // the bottom, in the same order, so the gesture does not have to be
    // relearned — only its altitude changed.
    Row {
        id: pomodoro

        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter

        visible: root.page === "pomodoro"
        spacing: Config.clockBarActionGap

        IconButton {
            width: Config.clockBarButtonSize
            height: Config.clockBarButtonSize

            icon: "rotate-ccw"
            iconSize: Config.clockBarGlyphSize
            hoverColor: Qt.alpha(Config.foregroundColor, 0.26)

            onClicked: {
                IslandService.interact();
                PomodoroService.reset();
            }

            // The cycle's markers survive a reset — it restarts this phase, not
            // your afternoon — and a long press is the way to clear them, which
            // is the same "hold for the destructive half" the island's power
            // actions use.
            longClickEnabled: true
            onLongClicked: {
                IslandService.interact();
                PomodoroService.clearCycle();
            }

            Tooltip { text: "Reset the phase · hold to clear the cycle" }
        }

        IconButton {
            width: Config.clockBarButtonSize
            height: Config.clockBarButtonSize

            icon: PomodoroService.running ? "pause" : "play"
            iconSize: Config.clockBarGlyphSize

            // Filled, and in the ring's own colour: the button and the ring it
            // drives must not disagree about whether this is a break (green), a
            // hold (amber) or focus. See ClockPomodoro.accent, which is the same
            // three cases — the view draws it, this presses it.
            buttonColor: Qt.alpha(PomodoroService.paused
                ? Config.amberColor
                : PomodoroService.onBreak
                    ? Config.greenColor : Config.foregroundColor, 0.9)
            iconColor: Config.backgroundColor

            onClicked: {
                IslandService.interact();
                PomodoroService.toggle();
            }

            Tooltip {
                text: PomodoroService.running ? "Pause"
                    : PomodoroService.paused ? "Resume"
                        : "Start " + PomodoroService.phaseName.toLowerCase()
            }
        }

        IconButton {
            width: Config.clockBarButtonSize
            height: Config.clockBarButtonSize

            icon: "skip-forward"
            iconSize: Config.clockBarGlyphSize
            hoverColor: Qt.alpha(Config.foregroundColor, 0.26)

            onClicked: {
                IslandService.interact();
                PomodoroService.skip();
            }

            Tooltip {
                text: PomodoroService.onBreak ? "Skip to focus" : "Skip to the break"
            }
        }
    }

    // ---- the timer ---------------------------------------------------------
    Row {
        id: timer

        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter

        visible: root.page === "timer"
        spacing: Config.clockBarActionGap

        IconButton {
            width: Config.clockBarButtonSize
            height: Config.clockBarButtonSize

            icon: "rotate-ccw"
            iconSize: Config.clockBarGlyphSize
            hoverColor: Qt.alpha(Config.foregroundColor, 0.26)

            onClicked: {
                IslandService.interact();
                TimerService.reset();
            }

            Tooltip { text: "Reset" }
        }

        IconButton {
            width: Config.clockBarButtonSize
            height: Config.clockBarButtonSize

            icon: TimerService.running ? "pause" : "play"
            iconSize: Config.clockBarGlyphSize
            buttonColor: Qt.alpha(TimerService.paused
                ? Config.amberColor : Config.foregroundColor, 0.9)
            iconColor: Config.backgroundColor

            onClicked: {
                IslandService.interact();
                TimerService.toggle();
            }

            Tooltip { text: TimerService.running ? "Pause" : "Start" }
        }

        // A plus rather than the "+1m" the page used to carry: the label was
        // worth its width in a row of three buttons at the bottom of an
        // otherwise empty page, and is not worth it in a 24px circle beside
        // eight tabs. The tooltip says the minute.
        IconButton {
            width: Config.clockBarButtonSize
            height: Config.clockBarButtonSize

            icon: "plus"
            iconSize: Config.clockBarGlyphSize
            hoverColor: Qt.alpha(Config.foregroundColor, 0.26)

            onClicked: {
                IslandService.interact();
                TimerService.bump();
            }

            Tooltip { text: "Add a minute" }
        }
    }

    // ---- the world clocks ---------------------------------------------------
    //
    // Re-resolve the zones, which is otherwise an hourly timer nobody can
    // reach. Worth a button for one case: a city sitting at "+0h" with the
    // others correct is a zone the system could not find, and pressing this
    // after fixing TZDIR is how you find out whether you fixed it.
    Row {
        id: world

        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter

        visible: root.page === "world"
        spacing: Config.clockBarActionGap

        IconButton {
            width: Config.clockBarButtonSize
            height: Config.clockBarButtonSize

            visible: root.worldPage !== null && !root.worldPage.adding
            icon: "refresh-cw"
            iconSize: Config.clockBarGlyphSize
            hoverColor: Qt.alpha(Config.foregroundColor, 0.26)

            // The same turn the weather's refresh does, off the same shared
            // animation: both are "gone to ask", and two spellings of that
            // would be two things to learn.
            iconRotation: spin.angle

            onClicked: {
                IslandService.interact();
                WorldClockService.resolve();
            }

            Tooltip {
                text: WorldClockService.resolving
                    ? "Resolving…" : "Re-resolve the time zones"
            }
        }

        IconButton {
            width: Config.clockBarButtonSize
            height: Config.clockBarButtonSize

            visible: root.worldPage !== null && !root.worldPage.adding
            icon: "plus"
            iconSize: Config.clockBarGlyphSize
            buttonColor: Qt.alpha(Config.foregroundColor, 0.85)
            iconColor: Config.backgroundColor
            hoverColor: Config.foregroundColor

            onClicked: {
                IslandService.interact();

                if (root.worldPage !== null)
                    root.worldPage.beginAdd();
            }

            Tooltip { text: "Add a time zone" }
        }

        IconButton {
            width: Config.clockBarButtonSize
            height: Config.clockBarButtonSize

            visible: root.worldPage !== null && root.worldPage.adding
            icon: "x"
            iconSize: Config.clockBarGlyphSize
            hoverColor: Qt.alpha(Config.foregroundColor, 0.26)

            onClicked: {
                IslandService.interact();
                ClockPanelService.closeWorldForm();
            }

            Tooltip { text: "Back to the clocks" }
        }
    }

    // ---- the alarms ----------------------------------------------------------
    //
    // Two clusters in one, because the page has two modes: the list's test-ring
    // and plus, or a single way out of the form. The form keeps its own Cancel
    // and Save — they are a decision with a sentence on them ("Save · Weekdays")
    // and a 24px circle cannot say that — so the bar's X is a *way back*, not a
    // second cancel.
    Row {
        id: alarms

        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter

        visible: root.page === "alarms"
        spacing: Config.clockBarActionGap

        IconButton {
            width: Config.clockBarButtonSize
            height: Config.clockBarButtonSize

            visible: root.alarmsPage !== null && !root.alarmsPage.adding
            icon: "bell"
            iconSize: Config.clockBarGlyphSize
            hoverColor: Qt.alpha(Config.foregroundColor, 0.26)

            // Preview what an alarm looks like, which is otherwise a thing you
            // can only learn by being woken up by one.
            onClicked: {
                IslandService.interact();
                AlarmService.ring(AlarmService.alarms.length > 0
                    ? AlarmService.alarms[0]
                    : { id: 0, hour: ClockService.now.getHours(),
                        minute: ClockService.now.getMinutes(),
                        label: "Test alarm", days: [], enabled: true,
                        lastFired: "" });
            }

            Tooltip { text: "Test ring" }
        }

        IconButton {
            width: Config.clockBarButtonSize
            height: Config.clockBarButtonSize

            visible: root.alarmsPage !== null && !root.alarmsPage.adding
            icon: "plus"
            iconSize: Config.clockBarGlyphSize
            buttonColor: Qt.alpha(Config.foregroundColor, 0.85)
            iconColor: Config.backgroundColor
            hoverColor: Config.foregroundColor

            onClicked: {
                IslandService.interact();

                if (root.alarmsPage !== null)
                    root.alarmsPage.beginAdd();
            }

            Tooltip { text: "New alarm" }
        }

        IconButton {
            width: Config.clockBarButtonSize
            height: Config.clockBarButtonSize

            visible: root.alarmsPage !== null && root.alarmsPage.adding
            icon: "x"
            iconSize: Config.clockBarGlyphSize
            hoverColor: Qt.alpha(Config.foregroundColor, 0.26)

            onClicked: {
                IslandService.interact();
                ClockPanelService.closeAlarmForm();
            }

            Tooltip { text: "Back to the alarms" }
        }
    }

    // ---- the tasks ------------------------------------------------------------
    Row {
        id: tasks

        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter

        visible: root.page === "tasks"
        spacing: Config.clockBarActionGap

        // Only there when there is something to clear, which is also what keeps
        // it from being a button you learn to ignore. It was a "Clear done"
        // capsule in the page's own header; the word went when the row did,
        // and the tooltip carries it.
        IconButton {
            width: Config.clockBarButtonSize
            height: Config.clockBarButtonSize

            visible: TasksService.doneCount > 0
            icon: "trash-2"
            iconSize: Config.clockBarGlyphSize
            hoverColor: Qt.alpha(Config.dangerColor, 0.45)

            onClicked: {
                IslandService.interact();
                TasksService.clearDone();
            }

            Tooltip {
                text: "Clear " + TasksService.doneCount + " done"
            }
        }

        // The field is a mode now rather than a permanent row, so this opens
        // and closes it — and the glyph says which, the way every other
        // two-mode cluster in this bar does. The page owns the gesture because
        // the field is the page's: the bar cannot put a cursor in it.
        IconButton {
            width: Config.clockBarButtonSize
            height: Config.clockBarButtonSize

            icon: ClockPanelService.taskFormOpen ? "x" : "plus"
            iconSize: Config.clockBarGlyphSize
            buttonColor: ClockPanelService.taskFormOpen
                ? Qt.alpha(Config.foregroundColor, 0.15)
                : Qt.alpha(Config.foregroundColor, 0.85)
            iconColor: ClockPanelService.taskFormOpen
                ? Config.foregroundColor : Config.backgroundColor
            hoverColor: Qt.alpha(Config.foregroundColor, 0.3)

            onClicked: {
                IslandService.interact();

                if (root.tasksPage === null)
                    return;

                if (ClockPanelService.taskFormOpen)
                    root.tasksPage.endAdd();
                else
                    root.tasksPage.beginAdd();
            }

            Tooltip { text: ClockPanelService.taskFormOpen ? "Done" : "New task" }
        }
    }

    // ---- the notes --------------------------------------------------------------
    //
    // The grid's one action, or the editor's three. The editor's delete is a
    // *hold* rather than a click: it is the only control in this panel that can
    // destroy something the user wrote, and the island's power actions set the
    // precedent for what that costs.
    Row {
        id: notes

        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter

        visible: root.page === "notes"
        spacing: Config.clockBarActionGap

        IconButton {
            width: Config.clockBarButtonSize
            height: Config.clockBarButtonSize

            visible: root.note !== null
            icon: "palette"
            iconSize: Config.clockBarGlyphSize

            // Wearing the note's own colour, so it is a readout as well as a
            // control — the grid behind the editor is colour-coded, and this is
            // the only place that says which one you are in.
            buttonColor: Qt.alpha(NotesService.colorFor(
                root.note !== null ? root.note.color : ""), 0.5)
            hoverColor: Qt.alpha(NotesService.colorFor(
                root.note !== null ? root.note.color : ""), 0.8)

            onClicked: {
                IslandService.interact();
                NotesService.cycleColor(root.noteId);
            }

            Tooltip { text: "Next colour" }
        }

        IconButton {
            width: Config.clockBarButtonSize
            height: Config.clockBarButtonSize

            visible: root.note !== null
            icon: "trash-2"
            iconSize: Config.clockBarGlyphSize
            hoverColor: Qt.alpha(Config.dangerColor, 0.45)

            // Hold, not click. `onClicked` is deliberately not connected: a
            // single press on the only destructive control in the panel must
            // not be enough, and a confirm dialog in a 320px surface is not a
            // thing this island has.
            longClickEnabled: true
            onLongClicked: {
                IslandService.interact();
                NotesService.remove(root.noteId);
                ClockPanelService.closeNote();
            }

            Tooltip { text: "Hold to delete this note" }
        }

        IconButton {
            width: Config.clockBarButtonSize
            height: Config.clockBarButtonSize

            icon: root.note !== null ? "check" : "plus"
            iconSize: Config.clockBarGlyphSize
            buttonColor: Qt.alpha(Config.foregroundColor, 0.85)
            iconColor: Config.backgroundColor
            hoverColor: Config.foregroundColor

            onClicked: {
                IslandService.interact();

                if (root.notesPage === null)
                    return;

                if (root.note !== null)
                    root.notesPage.closeEditor();
                else
                    root.notesPage.beginAdd();
            }

            Tooltip { text: root.note !== null ? "Done" : "New note" }
        }
    }
}
