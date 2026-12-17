pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

import "../config"

// Which view the clock panel is showing, and where its calendar is looking.
//
// The panel's own session state, split from the island exactly the way
// ControlService is: `IslandService.clockOpen` is *which surface the island
// shows*, and this is what is going on inside it. It lives in a service
// because the panel is a view and a view can be unloaded (DI-016) — scrolling
// to the pomodoro and then having the island hide must not lose the page, and
// the calendar's month must not reset because the cursor left the island.
//
// Nothing that *runs* is here: the pomodoro's phase, the timer's end and the
// alarms are each their own service, because they keep going with the panel
// closed and have nothing to do with which page is on screen.
Singleton {
    id: root

    // The views, in order. The tab rail renders these and the pager lays them
    // out, so adding one is a name here, a page in ClockView, a glyph in
    // ClockTabs and a cluster in ClockBarActions.
    //
    // Ordered by what the page is *about* rather than by when it was built:
    // today (the calendar, the weather), then what is counting (the pomodoro,
    // the timer, the other clocks, the alarms), then what is written down (the
    // tasks, the notes). Weather sits beside the calendar because the two
    // answer the same question about the same day.
    readonly property var pages: [
        "calendar", "weather", "pomodoro", "timer",
        "world", "alarms", "tasks", "notes"
    ]

    property int page: 0

    readonly property int pageCount: root.pages.length
    readonly property int lastPage: root.pageCount - 1
    readonly property string pageName: root.pages[root.page] ?? "calendar"

    function setPage(index: int): void {
        root.page = Math.max(0, Math.min(index, root.lastPage));
    }

    function pageIndex(name: string): int {
        return root.pages.indexOf(String(name ?? ""));
    }

    function showPage(name: string): void {
        const at = root.pageIndex(name);
        if (at >= 0)
            root.setPage(at);
    }

    // One step, clamped rather than wrapped.
    //
    // A pager that wraps would turn one scroll gesture at the end of the list
    // into a jump back to the start, which is the opposite of what the tab rail
    // promises: eight segments laid out in a row say "you are here in a short
    // line", and a line has ends. The island's *view* cycle wraps because it is
    // a cycle and says so.
    function cyclePage(delta: int): bool {
        const next = Math.max(0, Math.min(root.page + delta, root.lastPage));
        if (next === root.page)
            return false;

        root.page = next;
        return true;
    }

    // ---- the calendar's position -------------------------------------------
    //
    // Months from the current one, and the selected day as a yyyy-MM-dd key.
    //
    // An *offset* rather than a date, so "which month am I looking at" stays
    // correct across midnight and across the month ending while the panel is
    // open: zero always means the month today is in, and the view derives the
    // rest from ClockService's own day. A stored month would be a second copy
    // of the date, drifting from the first one at the worst possible moment.
    property int monthOffset: 0

    // "" for nothing selected. A key rather than a Date because that is what a
    // day cell can compare itself against without allocating — and because a
    // Date would carry a time, which a selected *day* does not have.
    property string selectedDay: ""

    function stepMonth(delta: int): void {
        root.monthOffset += delta;
    }

    function showMonth(offset: int): void {
        root.monthOffset = offset;
    }

    function selectDay(key: string): void {
        const value = String(key ?? "");
        root.selectedDay = root.selectedDay === value ? "" : value;
    }

    // ---- the alarms page's two modes --------------------------------------
    //
    // Whether the alarms page is showing its add form instead of its list.
    //
    // Here rather than in the view for the reason the page is: the panel is
    // destroyed whenever the island hides, and a form that vanished because
    // the cursor left the island would lose what was typed into it. It is also
    // what makes the form reachable from the IPC — it is otherwise only
    // reachable by clicking a 24px button, which is the same argument every
    // other surface in this island makes for having one.
    property bool alarmFormOpen: false

    function openAlarmForm(): void { root.alarmFormOpen = true; }
    function closeAlarmForm(): void { root.alarmFormOpen = false; }

    // ---- the notes page's two modes ---------------------------------------
    //
    // Which note is open in the editor, by id, or 0 for the grid. The same
    // split the alarms page makes and for the same reason — the panel is
    // destroyed whenever the island hides, and an editor that closed itself
    // because the cursor left the island would be a notepad that loses what you
    // were typing.
    //
    // An *id* rather than a flag, because opening a note and adding one are the
    // same mode with different contents; `NotesService.draftId` is the id a
    // brand-new note is given before it is first saved, so the editor never has
    // to carry a "is this new" of its own.
    property int noteOpen: 0

    function openNote(noteId: int): void { root.noteOpen = Math.max(0, noteId); }
    function closeNote(): void { root.noteOpen = 0; }

    // ---- the other two pages that have a mode ------------------------------
    //
    // The world page's zone picker, and the task page's input.
    //
    // The task one is the odd member of this family: the field is not a form,
    // it is one line with an Enter key, and it used to be on the page all the
    // time. It is behind the plus now for the reason every other page's
    // furniture moved into the bar — a control that is always there is a row of
    // the page spent on a thing you are usually not doing — and it is *here*
    // rather than in the view because the view is what the island hides.
    property bool worldFormOpen: false
    property bool taskFormOpen: false

    function openWorldForm(): void { root.worldFormOpen = true; }
    function closeWorldForm(): void { root.worldFormOpen = false; }

    function openTaskForm(): void { root.taskFormOpen = true; }
    function closeTaskForm(): void { root.taskFormOpen = false; }

    // ---- opening ----------------------------------------------------------
    //
    // A fresh open lands on whatever is *running* — a countdown is the thing
    // worth seeing, and the pomodoro outranks the timer the same way it does in
    // the collapsed island's pill — and on the calendar otherwise. Reopening
    // while the island is still up keeps the page, because then it is the same
    // visit.
    //
    // The calendar's own position is always reset: a month you scrolled to
    // three visits ago is not where you meant to land.
    function enter(): void {
        root.monthOffset = 0;

        if (PomodoroService.running || PomodoroService.paused)
            root.showPage("pomodoro");
        else if (TimerService.running || TimerService.paused)
            root.showPage("timer");
        else
            root.showPage("calendar");
    }

    // The island hid, taking the panel with it. Only the view's own position
    // resets: everything that runs is somebody else's state and keeps running.
    function reset(): void {
        root.page = 0;
        root.monthOffset = 0;
        root.selectedDay = "";
        root.alarmFormOpen = false;
        root.noteOpen = 0;
        root.worldFormOpen = false;
        root.taskFormOpen = false;
    }

    // Clock-panel IPC. The panel is otherwise only reachable by clicking the
    // time, so this is how its paging is exercised from a script — and the only
    // way to drive it without taking the keyboard off whatever the user is
    // typing in:
    //
    //   quickshell ipc call clock page 2
    //   quickshell ipc call clock state
    IpcHandler {
        target: "clock"

        function open(): void { IslandService.openClock(); }
        function close(): void { IslandService.closeClock(); }
        function toggle(): void { IslandService.toggleClock(); }

        function page(index: int): void { root.setPage(index); }

        // Named "view" and not "show": the CLI has its own `ipc show`
        // subcommand and rejects `ipc call clock show timer` before it ever
        // reaches the shell.
        function view(name: string): void { root.showPage(String(name)); }
        function next(): bool { return root.cyclePage(1); }
        function previous(): bool { return root.cyclePage(-1); }

        function month(offset: int): void { root.showMonth(offset); }

        // quickshell ipc call clock alarmForm true
        function alarmForm(open: bool): void { root.alarmFormOpen = open === true; }

        // quickshell ipc call clock note 3 — and `note 0` closes the editor
        function note(noteId: int): void { root.openNote(noteId); }

        function worldForm(open: bool): void { root.worldFormOpen = open === true; }
        function taskForm(open: bool): void { root.taskFormOpen = open === true; }

        function state(): string {
            return JSON.stringify({
                open: IslandService.clockOpen,
                page: root.page,
                pageName: root.pageName,
                pages: root.pages,
                monthOffset: root.monthOffset,
                selectedDay: root.selectedDay,
                alarmFormOpen: root.alarmFormOpen,
                noteOpen: root.noteOpen,
                worldFormOpen: root.worldFormOpen,
                taskFormOpen: root.taskFormOpen
            });
        }
    }
}
