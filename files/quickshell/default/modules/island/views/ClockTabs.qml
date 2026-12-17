// The segment Repeater's delegate reads `root` and the services from this file.
// Bound makes that capture explicit and checked at compile time rather than
// resolved through the creation context at runtime, which is the mechanism
// behind the standing delegate warnings elsewhere (DI-021). The segment
// declares its `index` and its `modelData` required.
pragma ComponentBehavior: Bound

import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

// The clock panel's tab rail: one circle per page, the one you are on lit.
//
// This replaces the column of five-pixel dots that used to sit on the panel's
// trailing edge, and the thing that forced the change was not the dots — it was
// what paged them. Up/Down moved the pager, so the arrow keys had nothing left
// to walk a page's own controls with: you could reach the alarms page and then
// not reach a single alarm on it. A rail is the readout *and* the control, so
// the keys it used to need go back to the page.
//
// **Glyphs with no words on them**, which is where this parts from ControlTabs.
// That rail carries the selected page's name because three segments can afford
// it; eight cannot — 8 x 28 + 7 x 4 is 252px of a 320px bar before the actions
// get any, and that is before a single label. So the segments are 24px circles
// with tooltips, and the lit one is what says where you are. See
// Config.clockBarHeight.
//
// That the pages do not caption themselves either is the same decision read
// from the other end: a heading saying "Notes" above a grid of notes is a
// second answer to a question the lit tab has already answered.
//
// It renders ClockPanelService's page list and owns nothing: the names, the
// order and which one is up are all there, because a view can be unloaded and a
// session must not be (DI-016).
Item {
    id: root

    // The glyph and the word for each page, keyed by the name
    // ClockPanelService publishes. Here rather than in the service for the
    // reason every other view/service split in the island is drawn that way
    // round: the service says *what the pages are*, this says what they look
    // like, and a glyph name is not session state.
    //
    // The order comes from `ClockPanelService.pages`, not from this — so a page
    // added there and not described here draws a bare circle, which is a loud
    // failure rather than a silent reordering.
    readonly property var labels: ({
        "calendar": { icon: "calendar", name: "Calendar" },
        "weather": { icon: "cloud-sun", name: "Weather" },
        "pomodoro": { icon: "coffee", name: "Pomodoro" },
        "timer": { icon: "timer", name: "Timer" },
        "world": { icon: "globe", name: "World clocks" },
        "alarms": { icon: "alarm-clock", name: "Alarms" },
        "tasks": { icon: "circle-check", name: "Tasks" },
        "notes": { icon: "sticky-note", name: "Notes" }
    })

    implicitWidth: rail.implicitWidth
    implicitHeight: Config.clockBarButtonSize

    width: root.implicitWidth
    height: root.implicitHeight

    Row {
        id: rail

        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter

        spacing: Config.clockTabGap

        Repeater {
            model: ClockPanelService.pages

            Item {
                id: tab

                required property int index
                required property string modelData

                readonly property var describe: root.labels[tab.modelData] ?? null
                readonly property bool current: tab.index === ClockPanelService.page

                width: Config.clockBarButtonSize
                height: Config.clockBarButtonSize

                // The corner this segment actually wears, so the keyboard ring
                // traces the circle instead of guessing one from the item's
                // proportions (see IslandModule.selectionRing)
                readonly property real keyboardRadius: Config.clockBarButtonSize / 2

                Rectangle {
                    anchors.fill: parent

                    radius: height / 2

                    // Lit for the page you are on, a dim tint for the seven you
                    // are not — the same 0.12/0.25 ground the control centre's
                    // rail uses, with the selected one taking the foreground
                    // outright. A segment that was merely *brighter* than its
                    // neighbours would be competing with the hover step for the
                    // same signal, and with eight of them that signal has to be
                    // readable at a glance.
                    color: tab.current ? Config.foregroundColor
                        : area.containsMouse
                            ? Qt.alpha(Config.foregroundColor, 0.25)
                            : Qt.alpha(Config.foregroundColor, 0.12)

                    Behavior on color {
                        ColorAnimation {
                            duration: Config.durationQuick
                            easing.type: Config.easingStandard
                        }
                    }
                }

                Icon {
                    anchors.centerIn: parent

                    name: tab.describe !== null ? tab.describe.icon : "circle"
                    size: Config.clockBarGlyphSize

                    // Inverted on the lit circle, the same way an active tile's
                    // glyph is
                    color: tab.current ? Config.backgroundColor : Config.foregroundColor

                    Behavior on color {
                        ColorAnimation {
                            duration: Config.durationQuick
                            easing.type: Config.easingStandard
                        }
                    }
                }

                // The segment's name, on every segment including the lit one —
                // the opposite of ControlTabs, which only tooltips the ones it
                // has not written the word on. Nothing here is ever written on,
                // so there is no segment that has nothing left to explain.
                //
                // A HoverHandler inside, so it coexists with the MouseArea
                // below: hover is single-winner for a MouseArea but not for a
                // handler, the same pairing the night light button uses.
                Tooltip {
                    text: tab.describe !== null ? tab.describe.name : tab.modelData
                }

                MouseArea {
                    id: area

                    anchors.fill: parent

                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor

                    // Takes no argument: the keyboard ring activates a
                    // MouseArea target by calling clicked(null), and a segment
                    // does the same thing whichever input reached it
                    onClicked: {
                        IslandService.interact();
                        ClockPanelService.setPage(tab.index);
                    }
                }
            }
        }
    }
}
