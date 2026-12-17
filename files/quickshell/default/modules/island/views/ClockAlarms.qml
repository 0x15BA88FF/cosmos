// The row and day Repeaters read ids from this file — `root`, `column`,
// `draft`. Bound makes those captures explicit and checked at compile time
// rather than resolved through the creation context at runtime (DI-021), and
// every model property they read is declared `required`.
pragma ComponentBehavior: Bound

import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

// The clock panel's sixth view: the alarms.
//
// Two modes in one page, swapped in place: the **list** and the **form** for
// adding one. A page this size cannot hold both — a time, a label, seven day
// toggles and two buttons is most of it — and a form that is always there would
// make the common case (looking at the list) the smaller half of the view.
//
// **No heading.** There used to be a "Next: 07:30 in 21h 52m" line across the
// top, and it went with the headings on the tasks and notes pages for one
// reason: the rows under it already say it. The first alarm in the list *is*
// the next one, the pill outside says so while the panel is shut
// (ClockIndicator, which reports an alarm that is merely coming as well
// as one that is going off), and the line cost a row of a 228px page to repeat
// what was directly below it.
//
// AlarmService owns the alarms, the file and the ringing. This draws them, and
// the only state it keeps is the draft being typed.
Item {
    id: root

    // Which mode is up. The flag is the service's — the panel is destroyed
    // whenever the island hides, and so is this view — while the *draft* below
    // is this view's own: an alarm that was never saved is not an alarm, and
    // losing a half-typed one to a closed island is the right amount of loss.
    //
    // The draft is cleared on the way in rather than on the way out, so a form
    // abandoned by paging away does not come back half filled.
    readonly property bool adding: ClockPanelService.alarmFormOpen

    // ---- the draft ---------------------------------------------------------
    //
    // Held here and not in the service: an alarm that was never saved is not an
    // alarm, and the service's list is the alarms. Opening the form seeds it
    // from the clock, because "an alarm near now" is what you are usually
    // setting.
    QtObject {
        id: draft

        property int hour: 7
        property int minute: 0
        property var days: []
    }

    function beginAdd(): void {
        const now = ClockService.now;

        draft.hour = now.getHours();
        draft.minute = now.getMinutes();
        draft.days = [];
        label.text = "";

        ClockPanelService.openAlarmForm();

        // The form takes the keyboard, unlike the task input which waits to be
        // clicked: opening this is a deliberate "I am creating something", and
        // the label is the only part of it you type. `callLater` because the
        // form is still invisible on the frame the flag flips, and an invisible
        // item cannot take focus — the same reason the launcher defers its own.
        Qt.callLater(() => label.forceActiveFocus());
    }

    function commitAdd(): void {
        AlarmService.add(draft.hour, draft.minute, label.text, draft.days);
        ClockPanelService.closeAlarmForm();
    }

    function stepHour(by: int): void {
        draft.hour = (draft.hour + by + 24) % 24;
    }

    function stepMinute(by: int): void {
        // Five-minute steps, because an alarm is set to a five, and 59 presses
        // to cross an hour is not a control. The hour is next door for the rest.
        const total = draft.hour * 60 + draft.minute + by * 5;
        const wrapped = (total + 1440) % 1440;

        draft.hour = Math.floor(wrapped / 60);
        draft.minute = wrapped % 60;
    }

    function toggleDay(day: int): void {
        const next = draft.days.slice();
        const at = next.indexOf(day);

        if (at === -1)
            next.push(day);
        else
            next.splice(at, 1);

        draft.days = next.sort((a, b) => a - b);
    }

    function two(value: int): string {
        return (value < 10 ? "0" : "") + value;
    }

    // The list the panel's wheel scrolls while this page is up — and only in
    // list mode: the form has nothing to scroll. ClockView owns the arithmetic
    // (see its `scrollList`).
    readonly property Flickable listFlick: root.adding ? null : flick

    // Whether a field in here holds the keyboard, forwarded up to the island
    // through ClockView — see IslandModule.keyboardActive.
    readonly property bool inputFocused: label.activeFocus

    // ---- the list ----------------------------------------------------------

    Flickable {
        id: flick

        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom

        visible: !root.adding
        contentHeight: column.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickDeceleration: 4000

        readonly property bool scrollable: flick.contentHeight > flick.height

        Column {
            id: column

            width: flick.width
            spacing: Config.clockAlarmRowSpacing

            Repeater {
                model: AlarmService.alarms

                Rectangle {
                    id: row

                    required property var modelData

                    readonly property var alarm: row.modelData

                    width: column.width
                    height: Config.clockAlarmRowHeight
                    radius: Config.clockAlarmRowRadius

                    color: Qt.alpha(Config.foregroundColor, 0.04)

                    // The time, and the label and repeat under it. A disabled
                    // alarm dims as a whole rather than losing its switch:
                    // every row has to stay readable, because the list is how
                    // you check what is set.
                    opacity: row.alarm.enabled ? 1 : 0.45

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Config.durationQuick
                            easing.type: Config.easingStandard
                        }
                    }

                    Text {
                        id: rowTime

                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.verticalCenter: parent.verticalCenter

                        text: AlarmService.timeWord(row.alarm)
                        font.pixelSize: 20
                        font.bold: true
                        color: Config.foregroundColor
                    }

                    Column {
                        anchors.left: rowTime.right
                        anchors.leftMargin: 10
                        anchors.right: rowSwitch.left
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter

                        spacing: 1

                        Text {
                            width: parent.width

                            visible: row.alarm.label !== ""
                            text: row.alarm.label
                            font.pixelSize: 12
                            color: Config.foregroundColor
                            elide: Text.ElideRight
                        }

                        Text {
                            width: parent.width

                            text: AlarmService.repeatWord(row.alarm.days)
                            font.pixelSize: 11
                            color: Qt.alpha(Config.foregroundColor, 0.5)
                            elide: Text.ElideRight
                        }
                    }

                    // The switch: a capsule with a knob, which is the one
                    // control shape in this shell that means "on or off" without
                    // a label. The island's other toggles are circles because
                    // they are *buttons* that happen to be lit; this is a state
                    // you flip.
                    Rectangle {
                        id: rowSwitch

                        anchors.right: rowTrash.left
                        anchors.rightMargin: 4
                        anchors.verticalCenter: parent.verticalCenter

                        width: 34
                        height: 20
                        radius: height / 2

                        color: row.alarm.enabled
                            ? Config.greenColor
                            : Qt.alpha(Config.foregroundColor, 0.2)

                        Behavior on color {
                            ColorAnimation {
                                duration: Config.durationQuick
                                easing.type: Config.easingStandard
                            }
                        }

                        Rectangle {
                            width: 14
                            height: 14
                            radius: width / 2
                            y: 3
                            x: row.alarm.enabled ? parent.width - width - 3 : 3
                            color: Config.backgroundColor

                            Behavior on x {
                                NumberAnimation {
                                    duration: Config.durationQuick
                                    easing.type: Config.easingStandard
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -4

                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor

                            property real keyboardRadius: rowSwitch.radius

                            onClicked: {
                                IslandService.interact();
                                AlarmService.toggleEnabled(row.alarm.id);
                            }

                            Tooltip {
                                text: row.alarm.enabled ? "Turn off" : "Turn on"
                            }
                        }
                    }

                    IconButton {
                        id: rowTrash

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
                            AlarmService.remove(row.alarm.id);
                        }

                        Tooltip { text: "Delete" }
                    }
                }
            }
        }
    }

    // Centred, like every other empty state in this panel: pinned under the
    // list it replaces, it read as a label with a blank page under it.
    Text {
        anchors.centerIn: parent

        visible: !root.adding && AlarmService.count === 0
        text: "No alarms yet"
        font.pixelSize: 12
        color: Qt.alpha(Config.foregroundColor, 0.35)
    }

    // ---- the form ----------------------------------------------------------
    //
    // Time, label, days, and the two buttons. Stepped rather than typed,
    // because a time is two numbers with known bounds and a text field would
    // need to parse "7:3", "0730" and "19.05" to find out — the hour wraps at
    // 24 and the minutes step by five, which is how alarms are actually set.
    Column {
        id: form

        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right

        visible: root.adding
        spacing: 8

        Row {
            anchors.horizontalCenter: parent.horizontalCenter

            spacing: 6

            // One stepper per field: the number between two chevrons, which is
            // the one shape that says "this goes up and down" without a label.
            Repeater {
                model: [{ hour: true }, { hour: false }]

                Row {
                    id: stepper

                    required property var modelData

                    spacing: 2

                    IconButton {
                        width: 22
                        height: 28
                        icon: "tray-chevron"
                        iconSize: 12
                        iconRotation: 90
                        buttonColor: "transparent"

                        onClicked: {
                            IslandService.interact();

                            if (stepper.modelData.hour)
                                root.stepHour(1);
                            else
                                root.stepMinute(1);
                        }
                    }

                    Text {
                        width: 34
                        height: 28

                        text: stepper.modelData.hour
                            ? root.two(draft.hour) : root.two(draft.minute)
                        font.pixelSize: 22
                        font.bold: true
                        color: Config.foregroundColor
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }

                    IconButton {
                        width: 22
                        height: 28
                        icon: "tray-chevron"
                        iconSize: 12
                        iconRotation: 270
                        buttonColor: "transparent"

                        onClicked: {
                            IslandService.interact();

                            if (stepper.modelData.hour)
                                root.stepHour(-1);
                            else
                                root.stepMinute(-1);
                        }
                    }
                }
            }
        }

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right

            height: Config.clockTaskInputHeight
            radius: height / 2
            color: label.activeFocus
                ? Qt.alpha(Config.foregroundColor, 0.16)
                : Qt.alpha(Config.foregroundColor, 0.08)

            TextInput {
                id: label

                anchors.left: parent.left
                anchors.leftMargin: 12
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter

                font.pixelSize: 12
                color: Config.foregroundColor
                selectByMouse: true
                selectionColor: Qt.alpha(Config.foregroundColor, 0.3)
                selectedTextColor: Config.backgroundColor
                clip: true

                // Enter saves the alarm, which is what Enter means in a form
                // with one field. Escape hands the keyboard back to the island
                // rather than closing anything — the same rule the task input
                // follows.
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        IslandService.interact();
                        root.commitAdd();
                        event.accepted = true;
                        return;
                    }

                    if (event.key === Qt.Key_Escape) {
                        label.focus = false;
                        event.accepted = true;
                    }
                }

                Text {
                    anchors.fill: parent

                    visible: label.text === ""
                    text: "Label (optional)"
                    font.pixelSize: 12
                    color: Qt.alpha(Config.foregroundColor, 0.4)
                    verticalAlignment: Text.AlignVCenter
                }
            }
        }

        // Mon to Sun, in that order, because the week starts on Monday
        // everywhere else in this panel. None selected is a one-shot, and the
        // line under the buttons says so rather than leaving it implied.
        Row {
            anchors.horizontalCenter: parent.horizontalCenter

            spacing: Config.clockDaySpacing

            Repeater {
                model: AlarmService.dayNames

                Rectangle {
                    id: day

                    required property var modelData
                    required property int index

                    readonly property bool on: draft.days.indexOf(day.index) !== -1

                    width: Config.clockDaySize
                    height: Config.clockDaySize
                    radius: width / 2

                    color: day.on
                        ? Config.foregroundColor
                        : dayArea.containsMouse
                            ? Qt.alpha(Config.foregroundColor, 0.18)
                            : Qt.alpha(Config.foregroundColor, 0.08)

                    Behavior on color {
                        ColorAnimation {
                            duration: Config.durationQuick
                            easing.type: Config.easingStandard
                        }
                    }

                    Text {
                        anchors.centerIn: parent

                        // The first letter only: seven three-letter labels do
                        // not fit across the page, and M T W T F S S is how a
                        // week reads at this size.
                        text: String(day.modelData).charAt(0)
                        font.pixelSize: 11
                        font.bold: day.on
                        color: day.on ? Config.backgroundColor : Config.foregroundColor
                    }

                    MouseArea {
                        id: dayArea

                        anchors.fill: parent

                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor

                        property real keyboardRadius: day.radius

                        onClicked: {
                            IslandService.interact();
                            root.toggleDay(day.index);
                        }

                        Tooltip { text: String(day.modelData) }
                    }
                }
            }
        }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter

            spacing: 8

            Rectangle {
                width: 80
                height: 26
                radius: height / 2
                color: cancelArea.containsMouse
                    ? Qt.alpha(Config.foregroundColor, 0.18)
                    : Qt.alpha(Config.foregroundColor, 0.08)

                Text {
                    anchors.centerIn: parent
                    text: "Cancel"
                    font.pixelSize: 11
                    color: Config.foregroundColor
                }

                MouseArea {
                    id: cancelArea

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor

                    property real keyboardRadius: 13

                    onClicked: {
                        IslandService.interact();
                        ClockPanelService.closeAlarmForm();
                    }
                }
            }

            Rectangle {
                width: 96
                height: 26
                radius: height / 2
                color: saveArea.containsMouse
                    ? Config.foregroundColor
                    : Qt.alpha(Config.foregroundColor, 0.85)

                Behavior on color {
                    ColorAnimation {
                        duration: Config.durationQuick
                        easing.type: Config.easingStandard
                    }
                }

                Text {
                    anchors.centerIn: parent
                    // Says what it will do, including when nothing is selected:
                    // "Save · Once" is the only place a one-shot is named
                    // before it has been created.
                    text: "Save · " + AlarmService.repeatWord(draft.days)
                    font.pixelSize: 11
                    font.bold: true
                    color: Config.backgroundColor
                }

                MouseArea {
                    id: saveArea

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor

                    property real keyboardRadius: 13

                    onClicked: {
                        IslandService.interact();
                        root.commitAdd();
                    }
                }
            }
        }
    }
}
