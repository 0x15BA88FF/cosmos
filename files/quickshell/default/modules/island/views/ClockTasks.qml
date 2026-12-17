// The row delegate reads ids from this file — `root`, `list`. Bound makes those
// captures explicit and checkable instead of resolved through the creation
// context at runtime, which is the mechanism behind the standing delegate
// warnings in the notification views (DI-021). Every model property it reads is
// declared `required`.
pragma ComponentBehavior: Bound

import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

// The clock panel's seventh view: a to-do list.
//
// Add a line, tick it, delete it, and it is still there after a restart —
// TasksService owns the list and the file, this draws them.
//
// Three things here are machinery the alarms view then reuses, which is why
// this view was built before it: a list that scrolls *inside* the page and
// hands the wheel back to the pager at its ends, a text field that shares
// keyboard focus with the island without the island fighting to take it back,
// and a row whose delete is a real target rather than a hover-only secret.
Item {
    id: root

    // The list the panel's wheel scrolls while this page is up. ClockView owns
    // the arithmetic — one copy of it rather than one per page (see its
    // `scrollList`) — and a page with nothing to scroll publishes null.
    readonly property Flickable listFlick: flick

    // ---- the add field's mode ---------------------------------------------
    //
    // Whether a field in here holds the keyboard, forwarded up to the island
    // through ClockView — see IslandModule.keyboardActive.
    readonly property bool inputFocused: field.activeFocus

    // Open the field and put the cursor in it. Published because the panel's
    // bar is what presses it (ClockBarActions) — the field is a mode now, and
    // the bar's plus is the only way into it.
    //
    // `callLater` because the field is still invisible on the frame the flag
    // flips, and an invisible item cannot take focus: the same reason the alarm
    // form and the note editor defer their own.
    function beginAdd(): void {
        ClockPanelService.openTaskForm();
        Qt.callLater(() => field.forceActiveFocus());
    }

    // Leaving the mode: Escape, the bar's plus a second time, or the page going
    // off screen. What was half-typed goes with it, which is the right amount
    // of loss for one line of text — the alarm form makes the same call.
    function endAdd(): void {
        field.text = "";
        field.focus = false;
        ClockPanelService.closeTaskForm();
    }

    // The page went off screen with the field still open: paged away, or the
    // island hid and reset the panel's position. Either is a close.
    onVisibleChanged: {
        if (!root.visible && ClockPanelService.taskFormOpen)
            root.endAdd();
    }

    // ---- the top of the page ----------------------------------------------
    //
    // A progress bar, and the input when it has been asked for. A Column, so
    // the list below anchors to whatever is actually there: a positioner skips
    // children that are not visible, which is exactly the behaviour wanted here
    // and exactly the behaviour that broke the pager one level up (see
    // ClockView) — the difference is that this stack *wants* to collapse.
    Column {
        id: top

        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right

        spacing: Config.clockHeaderGap

        // **How much of the list is done, as a bar.**
        //
        // This replaced the "2 left of 5" line that used to head the page, and
        // the trade is deliberate: the sentence was precise and had to be read,
        // where a bar is a glance and gives the list twenty of the page's
        // pixels back. The count is still exact in the tooltip, because "how
        // many" is a real question and a bar cannot answer it.
        //
        // Gone entirely when the list is empty: a progress bar at zero of zero
        // is a control reporting on nothing.
        Item {
            anchors.left: parent.left
            anchors.right: parent.right

            visible: TasksService.count > 0
            height: Config.clockTaskProgressHeight

            Rectangle {
                id: track

                anchors.fill: parent

                radius: height / 2
                color: Qt.alpha(Config.foregroundColor, 0.1)
            }

            Rectangle {
                height: parent.height
                radius: height / 2

                // Clamped at the track's own height so a single done task out
                // of twenty draws a dot rather than a sliver two pixels wide
                // with rounded ends that overlap into nothing — but *only* once
                // something is actually done. Clamping from zero drew that same
                // dot on a list nothing had been ticked on, which is a progress
                // bar reporting progress that has not happened.
                width: TasksService.doneCount === 0 ? 0
                    : Math.max(height, track.width
                        * TasksService.doneCount / TasksService.count)

                color: TasksService.openCount === 0
                    ? Config.greenColor : Config.foregroundColor

                Behavior on width {
                    NumberAnimation {
                        duration: Config.durationStandard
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

            // The sentence the header used to be, where a sentence belongs on a
            // page this size: behind the thing it describes.
            Tooltip { text: TasksService.summary }
        }

        // ---- adding --------------------------------------------------------
        //
        // A field and the Enter key, and **only once the plus has been
        // pressed**. It used to be on the page permanently, which spent a row
        // of a 228px view on a thing you are usually not doing — the same
        // argument that moved every page's actions into the bar. The mode is
        // ClockPanelService's, because the island hides this view.
        //
        // Focused as it appears, unlike the version that was always there:
        // asking for it *is* the "I am writing something", so there is nothing
        // left for a second click to mean. While it holds focus every key goes
        // to it rather than to the island — that is what a text field is — and
        // the island counts it as itself holding the keyboard
        // (IslandModule.keyboardActive reads `inputFocused`). Reading only its
        // own key handler, the island would conclude it had lost the keyboard
        // and start asserting Exclusive focus, which costs the pointer
        // client-wide. Exactly the launcher's problem, and the same answer.
        Rectangle {
            id: input

            anchors.left: parent.left
            anchors.right: parent.right

            visible: ClockPanelService.taskFormOpen
            height: Config.clockTaskInputHeight
            radius: height / 2

            color: root.inputFocused
                ? Qt.alpha(Config.foregroundColor, 0.16)
                : Qt.alpha(Config.foregroundColor, 0.08)

            Behavior on color {
                ColorAnimation {
                    duration: Config.durationQuick
                    easing.type: Config.easingStandard
                }
            }

            TextInput {
                id: field

                anchors.left: parent.left
                anchors.leftMargin: 12
                anchors.right: addButton.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter

                font.pixelSize: 12
                color: Config.foregroundColor
                selectByMouse: true
                selectionColor: Qt.alpha(Config.foregroundColor, 0.3)
                selectedTextColor: Config.backgroundColor
                clip: true

                // Enter adds and keeps the field focused, so a list is typed in
                // one go rather than one click per line. Escape hands the
                // keyboard back to the island *and closes the field*, which is
                // new: the field is a mode now, and leaving a mode is what
                // Escape means. Pressing it again then closes the panel, as it
                // always does.
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        IslandService.interact();

                        if (TasksService.add(field.text))
                            field.text = "";

                        event.accepted = true;
                        return;
                    }

                    if (event.key === Qt.Key_Escape) {
                        root.endAdd();
                        event.accepted = true;
                    }
                }

                Text {
                    anchors.fill: parent
                    anchors.verticalCenter: parent.verticalCenter

                    visible: field.text === ""
                    text: "What needs doing?"
                    font.pixelSize: 12
                    color: Qt.alpha(Config.foregroundColor, 0.4)
                    verticalAlignment: Text.AlignVCenter
                }
            }

            // Commit, for a hand that is already on the mouse. The bar's plus
            // opens this field; this one files what is in it, which is the only
            // thing left for a plus beside a non-empty text box to mean.
            IconButton {
                id: addButton

                anchors.right: parent.right
                anchors.rightMargin: 2
                anchors.verticalCenter: parent.verticalCenter

                width: Config.clockTaskInputHeight - 4
                height: Config.clockTaskInputHeight - 4

                icon: "plus"
                iconSize: 14
                buttonColor: "transparent"
                hoverColor: Qt.alpha(Config.foregroundColor, 0.26)

                onClicked: {
                    IslandService.interact();

                    if (TasksService.add(field.text))
                        field.text = "";
                    else
                        field.forceActiveFocus();
                }

                Tooltip { text: "Add a task" }
            }
        }
    }

    // ---- the list ----------------------------------------------------------
    //
    // A Flickable rather than a windowed slice (which is how the icon menu and
    // the device lists do it), because a to-do list is read by dragging through
    // it and the rows are cheap: ten or twenty Items, not a DBus menu that
    // republishes itself. The page's height is fixed, so this is the one view
    // whose content genuinely has to scroll.
    Flickable {
        id: flick

        anchors.top: top.bottom
        anchors.topMargin: Config.clockHeaderGap
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom

        contentHeight: column.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickDeceleration: 4000

        readonly property bool scrollable: flick.contentHeight > flick.height

        Column {
            id: column

            width: flick.width
            spacing: Config.clockTaskRowSpacing

            Repeater {
                model: TasksService.tasks

                Rectangle {
                    id: row

                    required property var modelData

                    readonly property var task: row.modelData

                    width: column.width
                    height: Config.clockTaskRowHeight
                    radius: Config.clockTaskRowRadius

                    color: area.containsMouse
                        ? Qt.alpha(Config.foregroundColor, 0.09)
                        : Qt.alpha(Config.foregroundColor, 0.04)

                    Behavior on color {
                        ColorAnimation {
                            duration: Config.durationQuick
                            easing.type: Config.easingStandard
                        }
                    }

                    // The check. Filled with a tick when done, an empty ring
                    // when not — the same vocabulary the device list's current
                    // row uses, at the size a 34px row can hold.
                    Rectangle {
                        id: check

                        anchors.left: parent.left
                        anchors.leftMargin: 8
                        anchors.verticalCenter: parent.verticalCenter

                        width: Config.clockTaskCheckSize
                        height: Config.clockTaskCheckSize
                        radius: width / 2

                        color: row.task.done
                            ? Config.greenColor : "transparent"
                        border.width: row.task.done ? 0 : 1.5
                        border.color: Qt.alpha(Config.foregroundColor, 0.35)

                        Behavior on color {
                            ColorAnimation {
                                duration: Config.durationQuick
                                easing.type: Config.easingStandard
                            }
                        }

                        Icon {
                            anchors.centerIn: parent

                            visible: row.task.done
                            name: "check"
                            size: 12
                            color: Config.backgroundColor
                        }
                    }

                    Text {
                        anchors.left: check.right
                        anchors.leftMargin: 9
                        anchors.right: trash.left
                        anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter

                        text: row.task.text
                        font.pixelSize: 12
                        font.strikeout: row.task.done
                        color: Config.foregroundColor
                        opacity: row.task.done ? 0.4 : 1
                        elide: Text.ElideRight
                    }

                    // Always there, not hover-only: a delete you have to
                    // discover by hovering is a delete that does not exist for
                    // the keyboard, and this row is a ring target.
                    IconButton {
                        id: trash

                        anchors.right: parent.right
                        anchors.rightMargin: 4
                        anchors.verticalCenter: parent.verticalCenter

                        width: 24
                        height: 24

                        icon: "trash-2"
                        iconSize: 13
                        buttonColor: "transparent"
                        hoverColor: Qt.alpha(Config.dangerColor, 0.35)

                        onClicked: {
                            IslandService.interact();
                            TasksService.remove(row.task.id);
                        }

                        Tooltip { text: "Delete" }
                    }

                    // The row itself marks it: the whole line is the target,
                    // not just the 18px circle, which is the same reason a
                    // control-centre tile is clickable rather than its icon.
                    // Declared before the trash button above it in paint order,
                    // so the delete still gets its own clicks.
                    MouseArea {
                        id: area

                        anchors.left: parent.left
                        anchors.right: trash.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom

                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor

                        property real keyboardRadius: Config.clockTaskRowRadius

                        onClicked: {
                            IslandService.interact();
                            TasksService.toggle(row.task.id);
                        }
                    }
                }
            }
        }
    }

    // Nothing on the list yet. One line where the rows would be, so an empty
    // list still looks like the view rather than like a view that failed to
    // load — the same thing the icon menu and the device lists do.
    //
    // Centred in the page rather than pinned under the stack. An empty state
    // is not the first row of a list that has none: tucked up at the top it
    // read as a label with a blank page under it, where in the middle it reads
    // as the page's answer. Every empty state in this panel sits here now.
    Text {
        anchors.centerIn: parent

        visible: TasksService.count === 0
        // Names the gesture, which it has to now that the field is behind the
        // plus: "type above to add one" described a text box that was always
        // on the page and is not there to type into any more.
        text: "Nothing on the list · press + to add"
        font.pixelSize: 12
        color: Qt.alpha(Config.foregroundColor, 0.35)
    }
}
