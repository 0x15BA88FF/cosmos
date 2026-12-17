// The chip Repeater's delegate reads `root` from this file. Bound makes that
// capture explicit and checked at compile time rather than resolved through the
// creation context at runtime (DI-021), and the chip declares every model
// property it reads required.
pragma ComponentBehavior: Bound

import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

// The clock, and everything the clock panel has to say while it is shut, as
// one object in the middle of the island.
//
// ---- why this is one widget and not five ----------------------------------
//
// The panel grew to eight pages, and the collapsed island grew a readout for
// each of the ones that can be *happening*: the weather, a countdown, an alarm,
// a list with something left on it. Added one at a time they were four separate
// widgets beside the time, each with its own hit target and its own gap, and
// they had two problems.
//
// They did not fit. Four chips at a widget's worth of padding each is most of
// a 24px-tall pill before the status and connectivity groups on either side get
// any, and the island is as wide as its content.
//
// And **nothing said they went to the same place.** Clicking the weather and
// clicking the timer both open the clock panel — on different tabs — which is
// exactly the relationship the control centre's rail makes obvious one level
// down and which four loose widgets in a row make invisible. The island already
// solves this twice: `SystemStatusIndicator` folds four meters into one glyph,
// `ConnectivityIndicator` folds three radios into one. This is the third
// application of the same move, and the first where the saving is not the
// point — **the grouping is**.
//
// So: one capsule, holding the time and a chip for each live thing, on one
// shared ground. The capsule is the "all of this is the clock" statement. Each
// chip still opens its own tab, because they are still different questions.
//
// Nothing in here is state. Every chip reads a service, and the services keep
// running with the island shut — which is the whole reason the chips exist.
Item {
    id: root

    // Which tab the panel should open on. Emitted rather than acted on, so the
    // view above decides what a click means — the same contract every other
    // indicator in that row has.
    signal activated(string page)

    // ---- what there is to say ----------------------------------------------
    //
    // One entry per live thing, in the order they are worth seeing. Built as a
    // list rather than as four declared chips so the capsule's width is the
    // sum of what is actually there, and so the order is one thing to read
    // rather than four `visible` bindings to cross-reference.
    //
    // A chip is { page, icon, text, color, ring, progress, pulse, tip }.
    // `ring` swaps the glyph for a progress ring, which is what a countdown
    // wants and what a temperature does not.
    readonly property var chips: {
        const out = [];

        // A ringing alarm first: it is the one thing here that is *happening
        // to you* rather than running in the background, and an alert card is
        // gone in seven seconds where this stays until it is dealt with.
        if (AlarmService.ringing !== null) {
            out.push({
                page: "alarms",
                icon: "bell",
                text: AlarmService.timeWord(AlarmService.ringing),
                color: Config.dangerColor,
                ring: false,
                progress: 0,
                pulse: true,
                tip: (AlarmService.ringing.label !== ""
                    ? AlarmService.ringing.label : "Alarm")
                    + " · " + AlarmService.timeWord(AlarmService.ringing)
            });
        }

        // The pomodoro and the timer, **both**, where the pill used to pick
        // one. They are not alternatives: a focus session with a kettle on is
        // two countdowns, and showing only the pomodoro made the timer you set
        // thirty seconds ago disappear. They are 40px each; there is room.
        if (PomodoroService.running || PomodoroService.paused) {
            out.push({
                page: "pomodoro",
                icon: "coffee",
                text: root.clock(PomodoroService.remaining),
                // Paused is amber and a break is green, exactly as the panel's
                // own rings are: the island must never be the one place that
                // disagrees about what a colour means.
                color: PomodoroService.paused ? Config.amberColor
                    : PomodoroService.onBreak
                        ? Config.greenColor : Config.foregroundColor,
                ring: true,
                progress: PomodoroService.progress,
                pulse: false,
                tip: PomodoroService.phaseName
                    + (PomodoroService.paused ? " · paused" : "")
            });
        }

        if (TimerService.running || TimerService.paused) {
            out.push({
                page: "timer",
                icon: "timer",
                text: root.clock(TimerService.remaining),
                color: TimerService.paused
                    ? Config.amberColor : Config.foregroundColor,
                ring: true,
                progress: TimerService.progress,
                pulse: false,
                tip: TimerService.paused ? "Timer paused" : "Timer running"
            });
        }

        // An alarm that has not gone off yet, and only while it is close
        // enough to be the next thing on your clock. A threshold rather than
        // always, because an alarm set for tomorrow morning is a setting and
        // not a state — see Config.alarmImminentMinutes. Suppressed while one
        // is actually ringing, which is the same alarm saying something louder.
        if (AlarmService.ringing === null && AlarmService.next !== null
                && AlarmService.next.inMs
                    <= Config.alarmImminentMinutes * 60000) {
            out.push({
                page: "alarms",
                icon: "bell",
                text: AlarmService.timeWord(AlarmService.next.alarm),
                // Not danger: nothing is wrong, and the difference between
                // this and a ringing alarm is that one is an event and the
                // other is a plan.
                color: Qt.alpha(Config.foregroundColor, 0.75),
                ring: false,
                progress: 0,
                pulse: false,
                tip: (AlarmService.next.alarm.label !== ""
                    ? AlarmService.next.alarm.label : "Next alarm")
                    + " · " + AlarmService.timeWord(AlarmService.next.alarm)
                    + " " + AlarmService.nextWord
            });
        }

        // What is left on the list. A *count*, not a progress bar: the panel's
        // page has the bar, and the question out here is "is there anything",
        // which a number answers and a bar makes you measure. Gone entirely
        // once the list is clear — a nagging zero is how an indicator teaches
        // you to stop looking at it.
        if (TasksService.openCount > 0) {
            out.push({
                page: "tasks",
                icon: "circle-check",
                text: String(TasksService.openCount),
                color: Config.foregroundColor,
                ring: false,
                progress: 0,
                pulse: false,
                tip: TasksService.summary
            });
        }

        // The weather last, and the only chip that is always there once it is
        // known. Everything above it comes and goes as things start and
        // finish; a readout that is permanent belongs on the outside of ones
        // that are not, or it shifts every time a timer ends.
        if (WeatherService.ready) {
            out.push({
                page: "weather",
                icon: WeatherService.icon,
                text: WeatherService.reading,
                // Stepped back while the reading is stale, which is the only
                // room this has to say so. The page says it in words.
                color: Qt.alpha(Config.foregroundColor,
                                WeatherService.stale ? 0.45 : 1),
                ring: false,
                progress: 0,
                pulse: false,
                tip: WeatherService.summary + " · feels "
                    + WeatherService.temp(WeatherService.current.feels)
                    + " · " + WeatherService.ageWord
            });
        }

        return out;
    }

    // mm:ss, and no hours: a pill is a glance, and a countdown long enough to
    // need an hours field is one the panel is for.
    function clock(ms: int): string {
        const total = Math.max(0, ms);
        const minutes = Math.floor(total / 60000);
        const seconds = Math.floor(total / 1000) % 60;

        if (minutes >= 60)
            return Math.floor(minutes / 60) + "h" + (minutes % 60);

        return minutes + ":" + (seconds < 10 ? "0" : "") + seconds;
    }

    implicitWidth: capsule.implicitWidth
    implicitHeight: Config.clockGroupHeight

    // ---- the capsule --------------------------------------------------------
    //
    // The ground that says these belong together, and the whole of the
    // "clicking any of this opens one surface" claim. Faint — 0.06 against the
    // island's own background — because it is a grouping and not a control:
    // the chips inside it are the targets, and a ground bright enough to read
    // as a button would be competing with them.
    //
    // It brightens as a whole on hover, which is the second half of the claim:
    // the group lights up wherever in it the cursor is, so three chips that
    // respond as one object are plainly one object.
    Rectangle {
        anchors.fill: capsule

        radius: height / 2
        color: Qt.alpha(Config.foregroundColor, groupHover.hovered ? 0.12 : 0.06)

        Behavior on color {
            ColorAnimation {
                duration: Config.durationQuick
                easing.type: Config.easingStandard
            }
        }

        // A handler and not a MouseArea: hover is single-winner for a
        // MouseArea, so one here would take it from the chips' own areas and
        // from their tooltips. A HoverHandler observes without claiming.
        HoverHandler { id: groupHover }
    }

    Row {
        id: capsule

        anchors.centerIn: parent

        height: Config.clockGroupHeight
        leftPadding: Config.clockGroupPadding
        rightPadding: Config.clockGroupPadding
        spacing: Config.clockGroupSpacing

        // ---- the time -------------------------------------------------------
        //
        // Still the first thing and still the way to the calendar. It carries
        // no background of its own: the capsule is the background now, and a
        // pill inside a pill would say the time was a different kind of thing
        // from the chips beside it.
        Item {
            id: timeChip

            width: timeLabel.implicitWidth
            height: Config.clockGroupHeight

            readonly property real keyboardRadius: Config.clockGroupHeight / 2

            scale: timeArea.pressed ? 0.88 : 1

            Behavior on scale {
                NumberAnimation {
                    duration: Config.durationInstant
                    easing.type: Config.easingStandard
                }
            }

            Text {
                id: timeLabel

                anchors.centerIn: parent

                text: Qt.formatDateTime(ClockService.now, "hh:mm AP")
                font.pixelSize: 12
                font.bold: true
                color: Config.foregroundColor
            }

            MouseArea {
                id: timeArea

                anchors.fill: parent

                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor

                // Takes no argument: the keyboard ring activates a MouseArea
                // target by calling clicked(null)
                onClicked: root.activated("calendar")
            }

            Tooltip {
                text: Qt.formatDateTime(ClockService.now, "dddd, MMMM d, yyyy")
            }
        }

        // ---- the chips ------------------------------------------------------
        Repeater {
            model: root.chips

            Item {
                id: chip

                required property var modelData

                width: Config.clockChipGlyphSize + Config.clockChipGap
                    + chipText.implicitWidth
                height: Config.clockGroupHeight

                readonly property real keyboardRadius: Config.clockGroupHeight / 2

                scale: chipArea.pressed ? 0.88 : 1

                Behavior on scale {
                    NumberAnimation {
                        duration: Config.durationInstant
                        easing.type: Config.easingStandard
                    }
                }

                // A ringing alarm pulses, which is the one thing in this row
                // that is an event rather than a reading. Pinned at 1 for
                // everything else, so the opacity below is a no-op there.
                property real pulse: 1

                SequentialAnimation on pulse {
                    running: chip.modelData.pulse === true
                    loops: Animation.Infinite

                    NumberAnimation {
                        to: 0.4
                        duration: Config.durationPulse
                        easing.type: Config.easingPulse
                    }
                    NumberAnimation {
                        to: 1.0
                        duration: Config.durationPulse
                        easing.type: Config.easingPulse
                    }
                }

                onModelDataChanged: if (chip.modelData.pulse !== true) chip.pulse = 1

                // A countdown gets a ring; everything else gets its glyph. The
                // ring is the readout a duration wants — it says how far
                // through you are without a second number — and a temperature
                // has nothing to be a fraction of.
                ProgressRing {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter

                    width: Config.clockChipGlyphSize
                    height: Config.clockChipGlyphSize

                    visible: chip.modelData.ring === true
                    thickness: Config.clockPillRingThickness
                    progress: chip.modelData.progress
                    color: chip.modelData.color
                }

                Icon {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter

                    visible: chip.modelData.ring !== true
                    name: chip.modelData.icon
                    size: Config.clockChipGlyphSize
                    color: chip.modelData.color
                    opacity: 0.5 + 0.5 * chip.pulse
                }

                Text {
                    id: chipText

                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter

                    text: chip.modelData.text
                    font.pixelSize: 11
                    font.bold: true
                    color: chip.modelData.color
                }

                MouseArea {
                    id: chipArea

                    anchors.fill: parent

                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor

                    onClicked: root.activated(chip.modelData.page)
                }

                Tooltip { text: chip.modelData.tip }
            }
        }
    }
}
