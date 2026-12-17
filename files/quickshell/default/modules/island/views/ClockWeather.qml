// The hour and day Repeaters read `root` and their rows from this file. Bound
// makes those captures explicit and checked at compile time rather than
// resolved through the creation context at runtime (DI-021), and every model
// property they read is declared `required`.
pragma ComponentBehavior: Bound

import QtQuick

import "../../common"
import "../../../config"
import "../../../services"

// The clock panel's second view: the weather.
//
// Three bands, in the order the question is actually asked. **Now** — a glyph,
// the temperature and what it is doing — then **the next few hours**, then **the
// next few days**. Nobody opens a weather panel to find out about Thursday
// first.
//
// Everything on it is WeatherService's: the fetch, the cache, the WMO code
// translation and the age of the reading. This draws them, and its one control
// (refresh) is in the panel's bar with every other page's.
//
// **A stale reading is shown rather than hidden**, with its age on the line
// under the place name. A panel that blanked itself the moment the network went
// would answer "what is the weather" with nothing, which is strictly worse than
// answering with this morning's and saying when it was taken — and a laptop
// spends a good part of its life with no route out.
Item {
    id: root

    readonly property bool ready: WeatherService.ready

    // The band heights are fixed and the hourly strip takes what is left, so
    // the three bands cannot argue about the page: this view is exactly
    // `clockPageHeight` like every other one (see ClockView).
    //
    // ---- now --------------------------------------------------------------
    //
    // The place on the first line where every other page puts its own name, so
    // the panel's first line always says what you are looking at. The age goes
    // beside it rather than under the temperature: it qualifies the whole
    // reading, not one number in it.
    Item {
        id: header

        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right

        height: Config.clockHeaderHeight

        Text {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter

            text: Config.weatherPlace
            font.pixelSize: 13
            font.bold: true
            color: Config.foregroundColor
        }

        // Amber once the reading is past `weatherStaleMinutes`, which is the
        // one case this line exists for — at four minutes old it is a detail,
        // at four hours it is the most important thing on the page.
        Text {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter

            text: WeatherService.loading
                ? "updating…"
                : WeatherService.failed && !root.ready
                    ? "no reading"
                    : WeatherService.ageWord
            font.pixelSize: 11
            color: WeatherService.stale && root.ready
                ? Config.amberColor
                : Qt.alpha(Config.foregroundColor, 0.45)
        }
    }

    // The glyph, the temperature, and the two lines beside them. Laid out as a
    // row and not centred, because the temperature is the thing the eye lands
    // on and a centred block would move it every time the number went from two
    // digits to one.
    Item {
        id: now

        anchors.top: header.bottom
        anchors.topMargin: Config.clockHeaderGap
        anchors.left: parent.left
        anchors.right: parent.right

        height: 56

        Icon {
            id: glyph

            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter

            name: WeatherService.icon
            size: 44
            color: Config.foregroundColor
            opacity: root.ready ? 1 : 0.35
        }

        Text {
            id: degrees

            anchors.left: glyph.right
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: -8

            text: WeatherService.reading
            font.pixelSize: 32
            font.bold: true
            color: Config.foregroundColor
        }

        Text {
            anchors.left: glyph.right
            anchors.leftMargin: 12
            anchors.top: degrees.bottom
            anchors.topMargin: -2

            text: WeatherService.word
            font.pixelSize: 11
            font.bold: true
            color: Qt.alpha(Config.foregroundColor, 0.6)
        }

        // Feels-like, humidity and wind, stacked on the right.
        //
        // Three facts and no labels on two of them: a droplet is humidity and a
        // gust is wind speed in any weather app ever written, where "feels 29°"
        // has to say the word because a bare second temperature beside the first
        // would be unreadable.
        Column {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter

            visible: root.ready
            spacing: 3

            Text {
                anchors.right: parent.right

                text: "feels " + WeatherService.temp(
                    root.ready ? WeatherService.current.feels : null)
                font.pixelSize: 11
                color: Qt.alpha(Config.foregroundColor, 0.55)
            }

            Row {
                anchors.right: parent.right

                spacing: 4

                Icon {
                    anchors.verticalCenter: parent.verticalCenter

                    name: "droplets"
                    size: 12
                    color: Qt.alpha(Config.foregroundColor, 0.55)
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter

                    text: root.ready
                        ? Math.round(WeatherService.current.humidity) + "%" : "--"
                    font.pixelSize: 11
                    color: Qt.alpha(Config.foregroundColor, 0.55)
                }
            }

            Row {
                anchors.right: parent.right

                spacing: 4

                Icon {
                    anchors.verticalCenter: parent.verticalCenter

                    name: "wind"
                    size: 12
                    color: Qt.alpha(Config.foregroundColor, 0.55)
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter

                    text: root.ready
                        ? Math.round(WeatherService.current.wind)
                            + " " + WeatherService.speedWord
                        : "--"
                    font.pixelSize: 11
                    color: Qt.alpha(Config.foregroundColor, 0.55)
                }
            }
        }
    }

    // ---- the next few hours --------------------------------------------------
    //
    // A row of columns rather than a chart: six points is not a shape, and a
    // sparkline across 296px would be three pixels of slope per hour. Each one
    // is the hour, its glyph, and its temperature.
    //
    // The chance of rain is under the glyph and *only when there is one worth
    // reporting* — a row of "0%" under six clear hours is noise, and the
    // threshold is what makes the number mean "bring something".
    Row {
        id: hourly

        anchors.top: now.bottom
        anchors.topMargin: Config.weatherBandGap
        anchors.left: parent.left
        anchors.right: parent.right

        height: Config.weatherHourHeight

        Repeater {
            model: WeatherService.hours

            Item {
                id: hour

                required property var modelData

                readonly property var describe: WeatherService.describe(
                    hour.modelData.code, hour.modelData.day)

                width: hourly.width / Math.max(1, WeatherService.hours.length)
                height: Config.weatherHourHeight

                Column {
                    anchors.centerIn: parent

                    spacing: 2

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter

                        text: hour.modelData.label
                        font.pixelSize: 10
                        color: Qt.alpha(Config.foregroundColor, 0.45)
                    }

                    Icon {
                        anchors.horizontalCenter: parent.horizontalCenter

                        name: hour.describe.icon
                        size: 16
                        color: Config.foregroundColor
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter

                        text: WeatherService.temp(hour.modelData.temp)
                        font.pixelSize: 11
                        font.bold: true
                        color: Config.foregroundColor
                    }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom

                    visible: hour.modelData.rain >= 20
                    text: hour.modelData.rain + "%"
                    font.pixelSize: 9
                    color: Config.blueColor
                }
            }
        }
    }

    // ---- the next few days ----------------------------------------------------
    //
    // High and low, with the low dimmed: two numbers of equal weight read as a
    // range you have to parse, and one of them is the one you dress for.
    Row {
        id: daily

        anchors.top: hourly.bottom
        anchors.topMargin: Config.weatherBandGap
        anchors.left: parent.left
        anchors.right: parent.right

        height: Config.weatherDayHeight

        Repeater {
            model: WeatherService.days

            Item {
                id: day

                required property var modelData
                required property int index

                readonly property var describe:
                    WeatherService.describe(day.modelData.code, true)

                width: daily.width / Math.max(1, WeatherService.days.length)
                height: Config.weatherDayHeight

                // Today's column is bedded, which is the only thing that says
                // "the big number above is this one" — the row is otherwise
                // four identical columns and the eye has nowhere to start.
                //
                // The bed is what sets this band's height, and the padding is
                // why: a card whose text runs to its own edges reads as a
                // clipped cell rather than a card, so the column inside it is
                // inset by `weatherDayPadding` on every side and the row is
                // that much taller. The three unbedded days keep the same
                // inset — their text has to line up with today's, and a column
                // that only paid for the padding when it was bedded would jump
                // a few pixels every midnight.
                Rectangle {
                    anchors.fill: parent
                    anchors.leftMargin: Config.weatherDayInset
                    anchors.rightMargin: Config.weatherDayInset

                    radius: Config.weatherDayRadius

                    visible: day.index === 0
                    color: Qt.alpha(Config.foregroundColor, 0.08)
                }

                Column {
                    anchors.centerIn: parent

                    spacing: Config.weatherDaySpacing

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter

                        text: day.modelData.label
                        font.pixelSize: 10
                        font.bold: day.index === 0
                        color: Qt.alpha(Config.foregroundColor,
                                        day.index === 0 ? 0.8 : 0.45)
                    }

                    Icon {
                        anchors.horizontalCenter: parent.horizontalCenter

                        name: day.describe.icon
                        size: 18
                        color: Config.foregroundColor
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter

                        text: WeatherService.temp(day.modelData.high)
                        font.pixelSize: 12
                        font.bold: true
                        color: Config.foregroundColor
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter

                        text: WeatherService.temp(day.modelData.low)
                        font.pixelSize: 10
                        color: Qt.alpha(Config.foregroundColor, 0.4)
                    }
                }
            }
        }
    }

    // Nothing has ever landed: no cache, and the first fetch has not come back
    // (or came back as a failure). One line where the bands would be, like every
    // other empty state in the island — a page of dashes reads as a view that
    // broke rather than one that is waiting.
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: now.bottom
        anchors.topMargin: 28

        visible: !root.ready
        text: WeatherService.loading
            ? "Checking the weather…"
            : "No reading yet · refresh to try again"
        font.pixelSize: 12
        color: Qt.alpha(Config.foregroundColor, 0.35)
    }
}
