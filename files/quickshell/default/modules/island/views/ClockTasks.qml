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

// The clock panel's sixth view: a to-do list.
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

    // ---- the wheel contract ----------------------------------------------
    //
    // The panel's wheel handler asks the current page for this before it
    // accumulates a page turn: a gesture spent scrolling the list must not also
    // count towards leaving it. Published to ClockView, which has no idea what
    // a list is (see its `listScroll`).
    //
    // Handing back *at the ends* is the whole point. A list that swallowed
    // every wheel event would trap the pager on this page; one that never did
    // would make a long list unreachable.
    function takeWheel(wheel): bool {
        if (!flick.scrollable)
            return false;

        const dy = wheel.pixelDelta.y !== 0
            ? wheel.pixelDelta.y : wheel.angleDelta.y;

        if (dy === 0)
            return false;

        // Scrolling down is a negative delta, and at the bottom the list has
        // nowhere to go — so the gesture belongs to the pager from there on.
        if (dy < 0 && flick.atYEnd)
            return false;

        if (dy > 0 && flick.atYBeginning)
            return false;

        flick.flick(0, dy * 12);
        return true;
    }

    // ---- the header -------------------------------------------------------
    //
    // What is left, and the one bulk action. "All 4 done" rather than "0 left",
    // because a finished list deserves to say so.
    Item {
        id: header

        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right

        height: Config.clockHeaderHeight

        Text {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter

            text: TasksService.summary
            font.pixelSize: 13
            font.bold: true
            color: Config.foregroundColor
        }

        // Only there when there is something to clear, which is also what
        // keeps it from being a button you learn to ignore.
        Rectangle {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter

            visible: TasksService.doneCount > 0
            width: clearText.implicitWidth + 16
            height: 20
            radius: height / 2

            color: clearArea.containsMouse
                ? Qt.alpha(Config.foregroundColor, 0.18)
                : Qt.alpha(Config.foregroundColor, 0.08)

            Behavior on color {
                ColorAnimation {
                    duration: Config.durationQuick
                    easing.type: Config.easingStandard
                }
            }

            Text {
                id: clearText

                anchors.centerIn: parent

                text: "Clear done"
                font.pixelSize: 10
                color: Qt.alpha(Config.foregroundColor, 0.8)
            }

            MouseArea {
                id: clearArea

                anchors.fill: parent

                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor

                property real keyboardRadius: 10

                onClicked: {
                    IslandService.interact();
                    TasksService.clearDone();
                }
            }
        }
    }

    // ---- adding ------------------------------------------------------------
    //
    // A field and the Enter key, with the field *not* focused until it is
    // clicked: this page is reached by scrolling, and a panel that grabbed the
    // keyboard on arrival would swallow the Up/Down that brought you here.
    //
    // While it does hold focus, every key goes to it rather than to the island
    // — that is what a text field is — so the island's own handler never sees
    // them. The island counts this field as holding the keyboard
    // (IslandModule.keyboardActive reads `inputFocused`), which it must: reading
    // only its own key handler, it would conclude it had lost the keyboard and
    // start asserting Exclusive focus, which costs the pointer client-wide.
    // Exactly the launcher's problem, and the same answer.
    readonly property bool inputFocused: field.activeFocus

    Rectangle {
        id: input

        anchors.top: header.bottom
        anchors.topMargin: Config.clockHeaderGap
        anchors.left: parent.left
        anchors.right: parent.right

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

            // Enter adds and keeps the field focused, so a list is typed in one
            // go rather than one click per line. Escape hands the keyboard back
            // to the island — it does *not* close the panel, which is what
            // Escape does everywhere else in the island: the field is a mode
            // inside a surface, and leaving the mode is the nearer meaning.
            // Pressing it again then closes the panel, as it always does.
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    IslandService.interact();

                    if (TasksService.add(field.text))
                        field.text = "";

                    event.accepted = true;
                    return;
                }

                if (event.key === Qt.Key_Escape) {
                    field.focus = false;
                    event.accepted = true;
                }
            }

            Text {
                anchors.fill: parent
                anchors.verticalCenter: parent.verticalCenter

                visible: field.text === "" && !field.activeFocus
                text: "Add a task"
                font.pixelSize: 12
                color: Qt.alpha(Config.foregroundColor, 0.4)
                verticalAlignment: Text.AlignVCenter
            }
        }

        // The pointer's way in, for a hand that is already on the mouse. It
        // takes focus rather than adding, because an empty field with the
        // cursor in it is what a plus next to a text box means.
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

            onClicked: {
                IslandService.interact();

                if (field.text !== "" && TasksService.add(field.text))
                    field.text = "";
                else
                    field.forceActiveFocus();
            }

            Tooltip { text: "Add a task" }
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

        anchors.top: input.bottom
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
    Text {
        anchors.horizontalCenter: flick.horizontalCenter
        anchors.top: flick.top
        anchors.topMargin: 16

        visible: TasksService.count === 0
        text: "Type above to add one"
        font.pixelSize: 12
        color: Qt.alpha(Config.foregroundColor, 0.35)
    }
}
