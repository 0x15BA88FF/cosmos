// The day Repeater's delegate reads `root` and `grid` from this file. Bound
// makes those captures explicit and checked at compile time rather than
// resolved through the creation context at runtime, which is the mechanism
// behind the standing delegate warnings elsewhere (DI-021). Every model
// property it reads is declared `required`.
pragma ComponentBehavior: Bound

import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

// The clock panel's first view: a month, as a 7x6 grid.
//
// **Always six rows**, whatever the month needs — February beginning on a
// Monday fits in four and a 31-day month beginning on a Sunday needs six, so a
// grid that sized itself to its month would change the panel's height as you
// paged through the year. This panel's one rule is that every view is the same
// height (see ClockView), and the calendar is the view that decides what that
// height is.
//
// Weeks start on Monday, which is what `Qt.locale()` would say here anyway;
// it is written down rather than asked, because a grid whose first column
// depends on a locale is a grid whose *weekday letters* and whose day
// arithmetic can disagree about which one it is.
//
// The wheel deliberately does nothing here: it belongs to the pager, so months
// move by the two buttons in the header and by clicking a neighbouring month's
// day. A grid that also took the wheel would make one gesture mean two things
// depending on where the pointer happened to be.
Item {
    id: root

    // ---- which month is on screen ----------------------------------------
    //
    // Derived from *today* plus the offset the service holds, never stored as a
    // date of its own. That is what keeps the month correct when the shell runs
    // past midnight — and past the end of a month, which is the case a stored
    // "shown month" gets wrong in the most confusing way: the grid would still
    // be drawing November while `today` had moved to December.
    readonly property date today: ClockService.today
    readonly property int offset: ClockPanelService.monthOffset

    readonly property int shownYear: {
        const month = root.today.getMonth() + root.offset;
        return root.today.getFullYear() + Math.floor(month / 12);
    }

    readonly property int shownMonth: {
        const month = (root.today.getMonth() + root.offset) % 12;
        return month < 0 ? month + 12 : month;
    }

    readonly property string monthName:
        Qt.formatDate(new Date(root.shownYear, root.shownMonth, 1), "MMMM yyyy")

    // ---- the grid's days --------------------------------------------------
    //
    // Forty-two dates, from the Monday on or before the first of the month.
    //
    // Built once per month rather than per cell, because the arithmetic is the
    // same for all of them and a cell that worked out its own date would do it
    // forty-two times for one answer. Each entry carries what a cell draws: the
    // day number, whether it belongs to this month, and its key.
    readonly property var days: {
        const first = new Date(root.shownYear, root.shownMonth, 1);

        // getDay() is 0 for Sunday; Monday-first wants Sunday to be the
        // seventh column, so a Sunday starts the grid six days back and not
        // in the week after.
        const weekday = (first.getDay() + 6) % 7;

        const start = new Date(root.shownYear, root.shownMonth, 1 - weekday);
        const out = [];

        for (let i = 0; i < 7 * Config.clockCalendarRows; i++) {
            const date = new Date(start.getFullYear(), start.getMonth(),
                                  start.getDate() + i);

            out.push({
                day: date.getDate(),
                month: date.getMonth(),
                inMonth: date.getMonth() === root.shownMonth
                    && date.getFullYear() === root.shownYear,
                // Months from the shown one, for a click on a neighbour: the
                // sign and size of the jump, rather than the date to jump to,
                // because the service's position is an offset.
                step: (date.getFullYear() - root.shownYear) * 12
                    + (date.getMonth() - root.shownMonth),
                key: Qt.formatDate(date, "yyyy-MM-dd")
            });
        }

        return out;
    }

    // ---- the header -------------------------------------------------------
    //
    // The month and year on the left, the two month buttons on the right. No
    // "today" button: the month is an offset from today, so paging back to it
    // is one or two presses and a third control for it would be a third thing
    // to aim at in a 24px-tall row.
    Item {
        id: header

        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right

        height: Config.clockHeaderHeight

        Text {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter

            text: root.monthName
            font.pixelSize: 13
            font.bold: true
            color: Config.foregroundColor
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter

            spacing: 2

            IconButton {
                width: Config.clockHeaderHeight
                height: Config.clockHeaderHeight

                icon: "tray-chevron"
                iconSize: 14
                buttonColor: "transparent"

                onClicked: ClockPanelService.stepMonth(-1)

                Tooltip { text: "Previous month" }
            }

            IconButton {
                width: Config.clockHeaderHeight
                height: Config.clockHeaderHeight

                icon: "tray-chevron"
                iconSize: 14
                iconRotation: 180
                buttonColor: "transparent"

                onClicked: ClockPanelService.stepMonth(1)

                Tooltip { text: "Next month" }
            }
        }
    }

    // ---- the weekday letters ---------------------------------------------
    //
    // Hand-written rather than pulled from the locale, for the reason the
    // Monday-first rule is: these have to agree with the day arithmetic above,
    // and a locale that disagreed would shift every date by a column.
    Row {
        id: weekdays

        anchors.top: header.bottom
        anchors.topMargin: Config.clockHeaderGap
        anchors.left: parent.left
        anchors.right: parent.right

        height: Config.clockWeekdayHeight

        Repeater {
            model: ["M", "T", "W", "T", "F", "S", "S"]

            Text {
                required property var modelData
                required property int index

                width: grid.cellWidth
                height: Config.clockWeekdayHeight

                text: modelData
                font.pixelSize: 10
                font.bold: true
                // The weekend letters step back, so the week's shape is
                // legible before any date is read
                color: Qt.alpha(Config.foregroundColor, index > 4 ? 0.35 : 0.55)
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
        }
    }

    // ---- the days ---------------------------------------------------------

    Grid {
        id: grid

        anchors.top: weekdays.bottom
        anchors.left: parent.left
        anchors.right: parent.right

        columns: 7
        rows: Config.clockCalendarRows

        readonly property real cellWidth: grid.width / grid.columns

        Repeater {
            model: root.days

            Item {
                id: cell

                required property var modelData

                readonly property bool inMonth: cell.modelData.inMonth
                readonly property bool today: cell.modelData.key === ClockService.todayKey
                readonly property bool selected:
                    cell.modelData.key === ClockPanelService.selectedDay

                width: grid.cellWidth
                height: Config.clockCellHeight

                // The bed: today is filled, a selected day is outlined, and
                // hover is the brightness step every other list in the island
                // uses. Today *and* selected is both — the fill says which day
                // it is, the outline says which day you picked, and they are
                // different questions.
                Rectangle {
                    anchors.centerIn: parent

                    width: Math.min(parent.width - 2, Config.clockCellHeight)
                    height: Config.clockCellHeight - 2
                    radius: Config.clockCellRadius

                    color: cell.today
                        ? Config.foregroundColor
                        : area.containsMouse
                            ? Qt.alpha(Config.foregroundColor, 0.12)
                            : "transparent"

                    border.width: cell.selected && !cell.today ? 1.5 : 0
                    border.color: Qt.alpha(Config.foregroundColor, 0.8)

                    Behavior on color {
                        ColorAnimation {
                            duration: Config.durationQuick
                            easing.type: Config.easingStandard
                        }
                    }

                    Text {
                        anchors.centerIn: parent

                        text: cell.modelData.day
                        font.pixelSize: 12
                        font.bold: cell.today || cell.selected
                        // A neighbouring month's day is dimmed, not disabled:
                        // clicking one jumps to that month, so it reads as
                        // further away rather than inert.
                        color: cell.today ? Config.backgroundColor : Config.foregroundColor
                        opacity: cell.inMonth ? 1 : Config.clockOutsideOpacity
                    }
                }

                MouseArea {
                    id: area

                    anchors.fill: parent

                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor

                    // The corner the bed wears, so the keyboard ring traces
                    // the cell instead of guessing a capsule from a 43x30 box
                    // (see IslandModule.selectionRing)
                    property real keyboardRadius: Config.clockCellRadius

                    // Takes no argument: the keyboard ring activates a
                    // MouseArea target by calling clicked(null), and a cell
                    // does the same thing whichever input reached it.
                    //
                    // A day in the month selects it; a day outside it jumps to
                    // its month, which is what makes the greyed-out rows a way
                    // *through* the calendar rather than decoration.
                    onClicked: {
                        IslandService.interact();

                        if (cell.inMonth) {
                            ClockPanelService.selectDay(cell.modelData.key);
                            return;
                        }

                        ClockPanelService.stepMonth(cell.modelData.step);
                        ClockPanelService.selectDay(cell.modelData.key);
                    }
                }
            }
        }
    }
}
