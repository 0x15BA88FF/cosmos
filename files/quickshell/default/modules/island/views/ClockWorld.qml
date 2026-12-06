// The city Repeater's delegate reads `root` and `column` from this file. Bound
// makes those captures explicit and checked at compile time rather than
// resolved through the creation context at runtime (DI-021), and it declares
// every model property it reads `required`.
pragma ComponentBehavior: Bound

import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

// The clock panel's fourth view: what time it is somewhere else.
//
// One row per city in `Config.worldClocks` — a display name and an IANA zone —
// with the local time on the right and how far away it is on the left. The
// arithmetic and the zone resolution are WorldClockService's; this draws the
// answer.
//
// No header. The dots say which view this is, the rows say what they are, and a
// title saying "World clocks" above three cities would be a label on the only
// thing it could be — the same reason the control centre has no title.
Item {
    id: root

    // The list scrolls inside the page and hands the wheel back at its ends,
    // the contract ClockView asks every page for (see its `listScroll`). Three
    // cities never scroll, so this normally declines and the gesture pages —
    // but a config with six of them works without this view knowing anything
    // about paging.
    function takeWheel(wheel): bool {
        if (!flick.scrollable)
            return false;

        const dy = wheel.pixelDelta.y !== 0
            ? wheel.pixelDelta.y : wheel.angleDelta.y;

        if (dy === 0)
            return false;

        if (dy < 0 && flick.atYEnd)
            return false;

        if (dy > 0 && flick.atYBeginning)
            return false;

        flick.flick(0, dy * 12);
        return true;
    }

    Flickable {
        id: flick

        anchors.fill: parent

        contentHeight: column.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickDeceleration: 4000

        readonly property bool scrollable: flick.contentHeight > flick.height

        Column {
            id: column

            width: flick.width
            spacing: 6

            // Centred while the cities fit and top-aligned once they do not, so
            // three sit in the middle of the page and six fill it.
            //
            // The column's own `y` rather than the Flickable's `topMargin`,
            // which changes what `atYBeginning` means — and that is the flag
            // takeWheel() reads to decide when the gesture belongs to the pager
            // instead. A margin would make "at the top" true at an offset.
            y: flick.scrollable
                ? 0 : Math.max(0, (flick.height - column.height) / 2)

            Repeater {
                model: WorldClockService.cities

                Item {
                    id: city

                    required property var modelData

                    width: column.width
                    height: Config.clockCityHeight

                    Column {
                        anchors.left: parent.left
                        anchors.right: time.left
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter

                        spacing: 2

                        Text {
                            width: parent.width

                            text: city.modelData.name
                            font.pixelSize: 13
                            font.bold: true
                            color: Config.foregroundColor
                            elide: Text.ElideRight
                        }

                        // "Today, +1h". One line, because the day and the
                        // distance are one fact about where this city is
                        // relative to here — and a city whose zone the system
                        // could not resolve says so rather than showing a
                        // confident, wrong "same time".
                        Text {
                            width: parent.width

                            text: city.modelData.known
                                ? city.modelData.day + ", " + city.modelData.offset
                                : "zone not found"
                            font.pixelSize: 11
                            color: Qt.alpha(Config.foregroundColor,
                                            city.modelData.known ? 0.5 : 0.35)
                            elide: Text.ElideRight
                        }
                    }

                    // The time, which is what the view is for: the largest
                    // thing on the row, and the thing the eye lands on.
                    Text {
                        id: time

                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter

                        text: WorldClockService.ready ? city.modelData.time : "--:--"
                        font.pixelSize: 22
                        font.bold: true
                        color: Config.foregroundColor
                        opacity: city.modelData.known ? 1 : 0.4
                    }
                }
            }
        }
    }

    // No cities configured at all. One line where the rows would be, like
    // every other empty state in the island — a blank page reads as a view
    // that failed rather than one with nothing to say.
    Text {
        anchors.centerIn: parent

        visible: WorldClockService.cities.length === 0
        text: "No cities in Config.worldClocks"
        font.pixelSize: 12
        color: Qt.alpha(Config.foregroundColor, 0.35)
    }
}
